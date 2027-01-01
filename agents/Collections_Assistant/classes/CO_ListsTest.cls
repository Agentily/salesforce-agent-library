/** Tests the read-only actions: the priority list, one account, and promises. */
@IsTest
private class CO_ListsTest {
  @TestSetup
  static void createRunner() {
    CO_TestData.createRunner();
  }

  // Records are created by the user who starts the tests, because triggers in
  // the org may need more access. The actions run as a user with the packaged one.
  private static List<CO_ListOverdue.Result> runListOverdue(
    List<CO_ListOverdue.Request> requests
  ) {
    List<CO_ListOverdue.Result> results;
    System.runAs(CO_TestData.getRunner()) {
      results = CO_ListOverdue.execute(requests);
    }
    return results;
  }

  private static List<CO_ExplainAccount.Result> runExplain(
    List<CO_ExplainAccount.Request> requests
  ) {
    List<CO_ExplainAccount.Result> results;
    System.runAs(CO_TestData.getRunner()) {
      results = CO_ExplainAccount.execute(requests);
    }
    return results;
  }

  private static List<CO_ListPromises.Result> runListPromises(
    List<CO_ListPromises.Request> requests
  ) {
    List<CO_ListPromises.Result> results;
    System.runAs(CO_TestData.getRunner()) {
      results = CO_ListPromises.execute(requests);
    }
    return results;
  }

  private static String listPage(String page) {
    CO_ListOverdue.Request request = new CO_ListOverdue.Request();
    request.page = page;
    CO_ListOverdue.Result result = runListOverdue(
      new List<CO_ListOverdue.Request>{ request }
    )[0];
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    return result.overdueList;
  }

  private static CO_ExplainAccount.Result explain(String reference) {
    CO_ExplainAccount.Request request = new CO_ExplainAccount.Request();
    request.accountRef = reference;
    return runExplain(new List<CO_ExplainAccount.Request>{ request })[0];
  }

  private static String listPromises(String daysAhead) {
    CO_ListPromises.Request request = new CO_ListPromises.Request();
    request.daysAhead = daysAhead;
    CO_ListPromises.Result result = runListPromises(
      new List<CO_ListPromises.Request>{ request }
    )[0];
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    return result.promiseList;
  }

  private static void assertContains(String text, String expected) {
    Assert.isTrue(
      text.contains(expected),
      'Expected "' + expected + '" in: ' + text
    );
  }

  @IsTest
  static void shouldListOldDebtFirst_WhenAmountsAreEqual() {
    List<Contact> customers = CO_TestData.createCustomers(
      new List<String>{ 'Recent Example', 'Old Example' }
    );
    CO_TestData.createInvoice(customers[0], 'NEW', 5, 100);
    CO_TestData.createInvoice(customers[1], 'OLD', 95, 100);
    Test.startTest();
    String text = listPage('1');
    Test.stopTest();
    assertContains(
      text,
      '1. Old Example: overdue ' +
        CO_TestData.money('100.00') +
        '. Priority 50 (oldest invoice 95 days overdue: 40; amount: 10; broken promises (0): 0).'
    );
    assertContains(text, '2. Recent Example: overdue ');
    assertContains(text, 'Rule: Priority points, 0 to 100.');
  }

  @IsTest
  static void shouldLeaveOutAccounts_WhenNothingIsCollectable() {
    List<Contact> customers = CO_TestData.createCustomers(
      new List<String>{ 'Not Due Example', 'Disputed Example' }
    );
    CO_TestData.createInvoice(customers[0], 'FUT', -5, 100);
    CO_TestData.createDispute(
      CO_TestData.createInvoice(customers[1], 'DIS', 40, 100)
    );
    Test.startTest();
    String text = listPage('1');
    Test.stopTest();
    assertContains(text, 'among those you can see: 0.');
    assertContains(text, 'overdue invoices are all in dispute: 1.');
  }

  @IsTest
  static void shouldMentionPromise_WhenOneIsWaiting() {
    Contact customer = CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME);
    CO_TestData.createInvoice(customer, 'P', 10, 100);
    CO_TestData.createPromise(customer.AccountId, 50, 3, 100);
    Test.startTest();
    String text = listPage('1');
    Test.stopTest();
    assertContains(
      text,
      'Promise waiting: ' +
        CO_TestData.money('50.00') +
        ' by ' +
        CO_Rules.formatDay(Date.today().addDays(3))
    );
  }

  @IsTest
  static void shouldReportGaps_WhenInvoicesCannotBeListed() {
    Contact loose = new Contact(LastName = 'No Account Example');
    insert loose;
    CO_TestData.createInvoice(loose, 'LOOSE', 10, 100);
    CO_TestData.createInvoice(
      CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME),
      'NODATE',
      null,
      100
    );
    Test.startTest();
    String text = listPage(null);
    Test.stopTest();
    assertContains(text, 'contact has no account you can see: 1.');
    assertContains(text, 'without a due date: 1.');
  }

  @IsTest
  static void shouldRankMixedCurrencies_WhenBandsDiffer() {
    CO_Position dollars = CO_TestData.buildPosition('Dollars');
    CO_TestData.addInvoice(dollars, 5, 20000, 'USD');
    CO_Position yen = CO_TestData.buildPosition('Yen');
    CO_TestData.addInvoice(yen, 5, 20000, 'JPY');
    Test.startTest();
    List<CO_Position> ranked = CO_ListOverdue.rank(
      new List<CO_Position>{ yen, dollars },
      new Map<String, CO_Rules.Band>{
        CO_Rules.DEFAULT_BAND => new CO_Rules.Band(1000, 10000),
        'JPY' => new CO_Rules.Band(150000, 1500000)
      }
    );
    Test.stopTest();
    Assert.areEqual(
      'Dollars',
      ranked[0].accountName,
      '20,000 dollars is high, 20,000 yen is low'
    );
  }

  @IsTest
  static void shouldPageThroughAccounts_WhenThereAreMany() {
    CO_TestData.createInvoices(
      CO_TestData.createManyCustomers(),
      'BULK',
      10,
      100
    );
    List<CO_ListOverdue.Request> requests = new List<CO_ListOverdue.Request>();
    for (Integer i = 1; i <= CO_TestData.BULK_SIZE; i++) {
      CO_ListOverdue.Request request = new CO_ListOverdue.Request();
      request.page = String.valueOf(Math.min(i, 27));
      requests.add(request);
    }
    Test.startTest();
    List<CO_ListOverdue.Result> results = runListOverdue(requests);
    Test.stopTest();
    Assert.areEqual(requests.size(), results.size(), 'One result per request');
    assertContains(results[0].overdueList, '\n10. Bulk Example 1009: ');
    assertContains(results[25].overdueList, '\n251. Bulk Example 1250: ');
    assertContains(results[26].overdueList, 'Page 26 of 26');
  }

  @IsTest
  static void shouldExplainEverything_WhenAccountHasAllKinds() {
    Contact customer = CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME);
    CO_TestData.createInvoice(customer, 'A', 10, 1250);
    CO_TestData.createInvoice(customer, 'B', 45, 200.50);
    CO_TestData.createInvoice(customer, 'C', -10, 80);
    Case dispute = CO_TestData.createDispute(
      CO_TestData.createInvoice(customer, 'D', 70, 999)
    );
    CO_TestData.createPromise(customer.AccountId, 100, -2, 2529.50);
    insert new Task(
      Subject = 'Called about payment',
      WhatId = customer.AccountId,
      Status = 'Completed'
    );
    Test.startTest();
    CO_ExplainAccount.Result result = explain('alder example');
    Test.stopTest();
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    String text = result.accountDetail;
    assertContains(
      text,
      'Overdue, not disputed: ' + CO_TestData.money('1,450.50') + '\n'
    );
    assertContains(
      text,
      '- 31 to 60 days: ' + CO_TestData.money('200.50') + '\n'
    );
    assertContains(text, '- 61 to 90 days: none');
    assertContains(
      text,
      'Open but not overdue, not disputed: ' + CO_TestData.money('80.00')
    );
    assertContains(
      text,
      CO_TestData.money('999.00') +
        ', case ' +
        [SELECT CaseNumber FROM Case WHERE Id = :dispute.Id]
        .CaseNumber
    );
    assertContains(text, 'broken, 2 days late');
    assertContains(text, 'task "Called about payment"');
  }

  @IsTest
  static void shouldUseNewestContact_WhenMeetingFollowsTask() {
    Contact customer = CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME);
    insert new Event(
      Subject = 'Review meeting',
      WhatId = customer.AccountId,
      StartDateTime = Datetime.now().addDays(-1),
      DurationInMinutes = 30
    );
    Test.startTest();
    CO_ExplainAccount.Result result = explain(customer.AccountId);
    Test.stopTest();
    assertContains(result.accountDetail, 'meeting "Review meeting"');
    assertContains(result.accountDetail, 'Open promises: none');
  }

  @IsTest
  static void shouldAskWhichAccount_WhenSeveralFit() {
    CO_TestData.createCustomers(
      new List<String>{ 'Birch Example North', 'Birch Example South' }
    );
    Test.startTest();
    CO_ExplainAccount.Result result = explain('Birch Example');
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'It must not guess');
    assertContains(result.errorMessage, 'Birch Example North (001');
    assertContains(result.errorMessage, 'Birch Example South (001');
  }

  @IsTest
  static void shouldPreferExactName_WhenOthersContainIt() {
    CO_TestData.createCustomers(
      new List<String>{ 'Birch Example', 'Birch Example South' }
    );
    Test.startTest();
    CO_ExplainAccount.Result result = explain('birch example');
    Test.stopTest();
    assertContains(result.accountDetail, 'Account: Birch Example\n');
  }

  @IsTest
  static void shouldFindNothing_WhenAccountIsUnknown() {
    Test.startTest();
    CO_ExplainAccount.Result result = explain('100% Nobody_');
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'There is no such account');
    Assert.areEqual('', result.accountDetail, 'No detail without an account');
    assertContains(result.errorMessage, 'No account with that name or Id');
  }

  @IsTest
  static void shouldAskForAccount_WhenReferenceIsBlank() {
    Assert.isTrue(
      explain(null).errorMessage.startsWith('Which account?'),
      'A blank reference must not match every account'
    );
  }

  @IsTest
  static void shouldExplainEach_WhenManyAccountsAreAsked() {
    List<Contact> customers = CO_TestData.createManyCustomers();
    CO_TestData.createInvoices(customers, 'BULK', 10, 100);
    List<CO_ExplainAccount.Request> requests = new List<CO_ExplainAccount.Request>();
    for (Contact customer : customers) {
      CO_ExplainAccount.Request request = new CO_ExplainAccount.Request();
      request.accountRef = customer.AccountId;
      requests.add(request);
    }
    Test.startTest();
    List<CO_ExplainAccount.Result> results = runExplain(requests);
    Test.stopTest();
    assertContains(results[250].accountDetail, 'Account: Bulk Example 1250');
    assertContains(results[250].accountDetail, 'BULK-251, due ');
  }

  @IsTest
  static void shouldSeparateBrokenFromDue_WhenListingPromises() {
    List<Contact> customers = CO_TestData.createCustomers(
      new List<String>{ 'Broken Example', 'Due Example', 'Later Example' }
    );
    CO_TestData.createInvoices(customers, 'P', 10, 100);
    CO_TestData.createPromise(customers[0].AccountId, 50, -3, 100);
    CO_TestData.createPromise(customers[1].AccountId, 50, 0, 100);
    CO_TestData.createPromise(customers[2].AccountId, 50, 20, 100);
    Test.startTest();
    String text = listPromises(null);
    Test.stopTest();
    assertContains(text, 'Broken promises, among accounts you can see: 1\n');
    assertContains(text, '- Broken Example: PR-');
    assertContains(text, ': broken, 3 days late.');
    assertContains(text, 'among accounts you can see: 1\n- Due Example: ');
    assertContains(text, ': due today.');
    Assert.isFalse(
      text.contains('Later Example'),
      'A promise due in 20 days is outside the 7 days'
    );
  }

  @IsTest
  static void shouldLookFurtherAhead_WhenAsked() {
    Contact customer = CO_TestData.createCustomer('Later Example');
    CO_TestData.createInvoice(customer, 'P', 10, 100);
    CO_TestData.createPromise(customer.AccountId, 50, 20, 100);
    assertContains(listPromises('30'), '- Later Example: PR-');
  }

  @IsTest
  static void shouldHidePromise_WhenPersonClosedIt() {
    Contact customer = CO_TestData.createCustomer('Closed Example');
    CO_TestData.createInvoice(customer, 'P', 10, 100);
    CO_Promise__c promise = CO_TestData.createPromise(
      customer.AccountId,
      50,
      -3,
      100
    );
    promise.Status__c = 'Cancelled';
    update promise;
    assertContains(
      listPromises('7'),
      'Broken promises, among accounts you can see: 0'
    );
  }

  @IsTest
  static void shouldListForEach_WhenManyRequestsArrive() {
    Contact customer = CO_TestData.createCustomer('Many Example');
    CO_TestData.createInvoice(customer, 'P', 10, 100);
    CO_TestData.createPromise(customer.AccountId, 50, -3, 100);
    List<CO_ListPromises.Request> requests = new List<CO_ListPromises.Request>();
    for (Integer i = 0; i < CO_TestData.BULK_SIZE; i++) {
      requests.add(new CO_ListPromises.Request());
    }
    Test.startTest();
    List<CO_ListPromises.Result> results = runListPromises(requests);
    Test.stopTest();
    assertContains(results[250].promiseList, '- Many Example: PR-');
  }
}
