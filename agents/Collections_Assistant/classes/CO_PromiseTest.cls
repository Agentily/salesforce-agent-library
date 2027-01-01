/** Tests checking and logging promises to pay. */
@IsTest
private class CO_PromiseTest {
  @TestSetup
  static void createRunner() {
    CO_TestData.createRunner();
  }

  // Records are created by the user who starts the tests, because triggers in
  // the org may need more access. The actions run as a user with the packaged one.
  private static List<CO_CheckPromise.Result> runCheck(
    List<CO_CheckPromise.Request> requests
  ) {
    List<CO_CheckPromise.Result> results;
    System.runAs(CO_TestData.getRunner()) {
      results = CO_CheckPromise.execute(requests);
    }
    return results;
  }

  private static List<CO_SavePromise.Result> runSave(
    List<CO_SavePromise.Request> requests
  ) {
    List<CO_SavePromise.Result> results;
    System.runAs(CO_TestData.getRunner()) {
      results = CO_SavePromise.execute(requests);
    }
    return results;
  }

  private static List<CO_PromiseOptions.Result> runOptions(
    List<CO_PromiseOptions.Request> requests
  ) {
    List<CO_PromiseOptions.Result> results;
    System.runAs(CO_TestData.getRunner()) {
      results = CO_PromiseOptions.execute(requests);
    }
    return results;
  }

  private static CO_CheckPromise.Request ask(
    String reference,
    String amount,
    String currencyCode,
    String promiseDate
  ) {
    CO_CheckPromise.Request request = new CO_CheckPromise.Request();
    request.accountRef = reference;
    request.amount = amount;
    request.currencyCode = currencyCode;
    request.promiseDate = promiseDate;
    return request;
  }

  private static CO_CheckPromise.Result check(
    String amount,
    String currencyCode,
    String promiseDate
  ) {
    return runCheck(
      new List<CO_CheckPromise.Request>{
        ask(CO_TestData.ACCOUNT_NAME, amount, currencyCode, promiseDate)
      }
    )[0];
  }

  private static String inDays(Integer days) {
    return String.valueOf(Date.today().addDays(days));
  }

  private static CO_SavePromise.Request toSave(
    CO_CheckPromise.Result shown,
    String amount,
    String promiseDate
  ) {
    CO_SavePromise.Request request = new CO_SavePromise.Request();
    request.accountId = shown.accountId;
    request.amount = amount;
    request.currencyCode = shown.checkedCurrency;
    request.promiseDate = promiseDate;
    request.confirmedSummary = shown.summary;
    return request;
  }

  private static Contact createOverdueCustomer() {
    Contact customer = CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME);
    CO_TestData.createInvoice(customer, 'INV', 10, 1250);
    return customer;
  }

  private static void assertRefused(
    CO_CheckPromise.Result result,
    String expected
  ) {
    Assert.isFalse(result.isSuccess, 'It should be refused');
    Assert.areEqual('', result.summary, 'No summary when refused');
    Assert.isTrue(
      result.errorMessage.contains(expected),
      'Expected "' + expected + '" in: ' + result.errorMessage
    );
  }

  @IsTest
  static void shouldSummarize_WhenPromiseIsValid() {
    createOverdueCustomer();
    Test.startTest();
    CO_CheckPromise.Result result = check('1,250.00', null, inDays(60));
    Test.stopTest();
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    Assert.areEqual(
      'Account: ' +
        CO_TestData.ACCOUNT_NAME +
        '\nPromised amount: ' +
        CO_TestData.money('1,250.00') +
        '\nTo be paid by: ' +
        CO_Rules.formatDay(Date.today().addDays(60)) +
        '\nOpen balance outside disputes: ' +
        CO_TestData.money('1,250.00'),
      result.summary,
      'The text to confirm'
    );
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM CO_Promise__c],
      'Checking saves nothing'
    );
  }

  @IsTest
  static void shouldRefuse_WhenAmountIsMoreThanBalance() {
    createOverdueCustomer();
    assertRefused(
      check('1250.01', null, inDays(5)),
      'which is ' + CO_TestData.money('1,250.00')
    );
  }

  @IsTest
  static void shouldRefuse_WhenAmountIsNotClear() {
    createOverdueCustomer();
    for (
      String amount : new List<String>{
        null,
        '',
        'half',
        '-5',
        '1.234,50',
        '12,50',
        '10.123',
        '5k'
      }
    ) {
      assertRefused(check(amount, null, inDays(5)), 'The amount is not clear');
    }
  }

  @IsTest
  static void shouldRefuse_WhenAmountIsZero() {
    createOverdueCustomer();
    assertRefused(check('0', null, inDays(5)), 'more than zero');
  }

  @IsTest
  static void shouldRefuse_WhenDateIsPast() {
    createOverdueCustomer();
    assertRefused(check('10', null, inDays(-1)), 'in the past');
  }

  @IsTest
  static void shouldRefuse_WhenDateIsTooFarAhead() {
    createOverdueCustomer();
    assertRefused(check('10', null, inDays(61)), 'up to 60 days ahead');
  }

  @IsTest
  static void shouldRefuse_WhenDateIsImpossible() {
    createOverdueCustomer();
    for (
      String value : new List<String>{
        null,
        'next Friday',
        '2027-02-30',
        '2027-13-01'
      }
    ) {
      assertRefused(check('10', null, value), 'not a valid date');
    }
  }

  @IsTest
  static void shouldRefuse_WhenCurrencyHasNoBalance() {
    createOverdueCustomer();
    assertRefused(
      check('10', 'XXX', inDays(5)),
      'no open balance in that currency'
    );
  }

  @IsTest
  static void shouldAskForCurrency_WhenAccountHasTwo() {
    CO_Position position = CO_TestData.buildPosition('Two');
    CO_TestData.addInvoice(position, 5, 900, 'USD');
    CO_TestData.addInvoice(position, 5, 300, 'EUR');
    CO_PromiseChecker.Order item = new CO_PromiseChecker.Order();
    item.amount = '400';
    item.promiseDate = inDays(5);
    String reason = '';
    try {
      CO_PromiseChecker.fill(new CO_PromiseChecker.Proposal(), item, position);
      Assert.fail('A currency must be chosen');
    } catch (CO_Rules.CollectionsException e) {
      reason = e.getMessage();
    }
    Assert.areEqual(
      'Which currency? Open balance outside disputes: EUR 300.00; USD 900.00.',
      reason,
      'It lists each currency apart'
    );
  }

  @IsTest
  static void shouldCheckOneCurrency_WhenAccountHasTwo() {
    CO_Position position = CO_TestData.buildPosition('Two');
    CO_TestData.addInvoice(position, 5, 900, 'USD');
    CO_TestData.addInvoice(position, 5, 300, 'EUR');
    CO_PromiseChecker.Order item = new CO_PromiseChecker.Order();
    item.amount = '400';
    item.currencyCode = 'eur';
    item.promiseDate = inDays(5);
    String reason = '';
    try {
      CO_PromiseChecker.fill(new CO_PromiseChecker.Proposal(), item, position);
      Assert.fail('400 is more than the euro balance');
    } catch (CO_Rules.CollectionsException e) {
      reason = e.getMessage();
    }
    Assert.isTrue(
      reason.endsWith('which is EUR 300.00.'),
      'The dollar balance must not count: ' + reason
    );
  }

  @IsTest
  static void shouldRefuse_WhenBalanceIsDisputed() {
    Contact customer = CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME);
    CO_TestData.createDispute(
      CO_TestData.createInvoice(customer, 'DIS', 10, 100)
    );
    assertRefused(
      check('10', null, inDays(5)),
      'no open balance outside a dispute'
    );
  }

  @IsTest
  static void shouldRefuse_WhenAnotherPromiseIsWaiting() {
    Contact customer = createOverdueCustomer();
    CO_TestData.createPromise(customer.AccountId, 100, 3, 1250);
    assertRefused(
      check('10', null, inDays(5)),
      'already has a promise that is waiting'
    );
  }

  @IsTest
  static void shouldAllowNewPromise_WhenEarlierOneIsBroken() {
    Contact customer = createOverdueCustomer();
    CO_TestData.createPromise(customer.AccountId, 100, -3, 1250);
    Assert.isTrue(
      check('10', null, inDays(5)).isSuccess,
      'A broken promise does not block a new one'
    );
  }

  @IsTest
  static void shouldLogPromise_WhenConfirmed() {
    Contact customer = createOverdueCustomer();
    CO_TestData.createDispute(
      CO_TestData.createInvoice(customer, 'DIS', 10, 100)
    );
    CO_CheckPromise.Result shown = check('500', null, inDays(5));
    Test.startTest();
    CO_SavePromise.Result result = runSave(
      new List<CO_SavePromise.Request>{ toSave(shown, '500', inDays(5)) }
    )[0];
    Test.stopTest();
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    CO_Promise__c saved = [
      SELECT
        Id,
        Name,
        Account__c,
        Amount__c,
        Currency_Code__c,
        Promise_Date__c,
        Open_Balance_Before__c,
        Status__c
      FROM CO_Promise__c
    ];
    Assert.areEqual(result.promiseId, saved.Id, 'The Id of the record');
    Assert.areEqual(customer.AccountId, saved.Account__c, 'The account');
    Assert.areEqual(500, saved.Amount__c, 'The amount');
    Assert.areEqual(
      CO_TestData.getCurrency(),
      saved.Currency_Code__c,
      'Currency'
    );
    Assert.areEqual(Date.today().addDays(5), saved.Promise_Date__c, 'The date');
    Assert.areEqual(
      1350,
      saved.Open_Balance_Before__c,
      'The whole open balance, disputed invoice included'
    );
    Assert.areEqual('Open', saved.Status__c, 'The status');
    Assert.isTrue(result.message.contains(saved.Name), result.message);
  }

  @IsTest
  static void shouldLogOnce_WhenSamePromiseArrivesTwice() {
    createOverdueCustomer();
    CO_SavePromise.Request request = toSave(
      check('500', null, inDays(5)),
      '500',
      inDays(5)
    );
    Test.startTest();
    List<CO_SavePromise.Result> results = runSave(
      new List<CO_SavePromise.Request>{ request, request }
    );
    CO_SavePromise.Result later = runSave(
      new List<CO_SavePromise.Request>{ request }
    )[0];
    Test.stopTest();
    Assert.isTrue(results[0].isSuccess, 'The first is logged');
    Assert.isFalse(results[1].isSuccess, 'The same call can\'t log it twice');
    Assert.isFalse(later.isSuccess, 'A later call can\'t log it again');
    Assert.areEqual(1, [SELECT COUNT() FROM CO_Promise__c], 'One promise');
  }

  @IsTest
  static void shouldSaveNothing_WhenAmountDiffersFromConfirmed() {
    createOverdueCustomer();
    CO_CheckPromise.Result shown = check('500', null, inDays(5));
    Test.startTest();
    CO_SavePromise.Result result = runSave(
      new List<CO_SavePromise.Request>{ toSave(shown, '600', inDays(5)) }
    )[0];
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'Only the confirmed text may be saved');
    Assert.areEqual(0, [SELECT COUNT() FROM CO_Promise__c], 'Nothing saved');
  }

  @IsTest
  static void shouldSaveNothing_WhenRuleFailsAtSaveTime() {
    createOverdueCustomer();
    CO_CheckPromise.Result shown = check('500', null, inDays(5));
    BL_Invoice__c invoice = [SELECT Id FROM BL_Invoice__c LIMIT 1];
    invoice.Status__c = 'Paid';
    update invoice;
    Test.startTest();
    CO_SavePromise.Result result = runSave(
      new List<CO_SavePromise.Request>{ toSave(shown, '500', inDays(5)) }
    )[0];
    Test.stopTest();
    Assert.isTrue(
      result.errorMessage.startsWith('The promise was not logged. '),
      result.errorMessage
    );
    Assert.areEqual(0, [SELECT COUNT() FROM CO_Promise__c], 'Nothing saved');
  }

  @IsTest
  static void shouldLogEach_WhenManyAreConfirmed() {
    List<Contact> customers = CO_TestData.createManyCustomers();
    CO_TestData.createInvoices(customers, 'BULK', 10, 100);
    List<CO_CheckPromise.Request> requests = new List<CO_CheckPromise.Request>();
    for (Contact customer : customers) {
      requests.add(ask(customer.AccountId, '50', null, inDays(5)));
    }
    Test.startTest();
    List<CO_SavePromise.Request> confirmed = new List<CO_SavePromise.Request>();
    for (CO_CheckPromise.Result shown : runCheck(requests)) {
      confirmed.add(toSave(shown, '50', inDays(5)));
    }
    runSave(confirmed);
    Test.stopTest();
    Assert.areEqual(
      CO_TestData.BULK_SIZE,
      [SELECT COUNT() FROM CO_Promise__c],
      'One promise per account'
    );
  }

  @IsTest
  static void shouldReturnDates_WhenOptionsAreAsked() {
    CO_PromiseOptions.Request request = new CO_PromiseOptions.Request();
    request.separator = ', ';
    CO_PromiseOptions.Result result = runOptions(
      new List<CO_PromiseOptions.Request>{ request }
    )[0];
    Assert.isTrue(result.today.endsWith(', ' + inDays(0)), result.today);
    Assert.areEqual(inDays(60), result.latestDate, 'The latest date');
  }
}
