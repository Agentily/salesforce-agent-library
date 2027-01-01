/** Tests writing and saving reminder drafts. */
@IsTest
private class CO_ReminderTest {
  @TestSetup
  static void createRunner() {
    CO_TestData.createRunner();
  }

  // Records are created by the user who starts the tests, because triggers in
  // the org may need more access. The actions run as a user with the packaged one.
  private static List<CO_PrepareReminder.Result> runPrepare(
    List<CO_PrepareReminder.Request> requests
  ) {
    List<CO_PrepareReminder.Result> results;
    System.runAs(CO_TestData.getRunner()) {
      results = CO_PrepareReminder.execute(requests);
    }
    return results;
  }

  private static List<CO_SaveReminder.Result> runSave(
    List<CO_SaveReminder.Request> requests
  ) {
    List<CO_SaveReminder.Result> results;
    System.runAs(CO_TestData.getRunner()) {
      results = CO_SaveReminder.execute(requests);
    }
    return results;
  }

  private static CO_PrepareReminder.Result prepare(
    String reference,
    String tone,
    String note
  ) {
    CO_PrepareReminder.Request request = new CO_PrepareReminder.Request();
    request.accountRef = reference;
    request.tone = tone;
    request.note = note;
    return runPrepare(new List<CO_PrepareReminder.Request>{ request })[0];
  }

  private static CO_SaveReminder.Request toSave(
    CO_PrepareReminder.Result shown
  ) {
    CO_SaveReminder.Request request = new CO_SaveReminder.Request();
    request.accountId = shown.accountId;
    request.tone = shown.checkedTone;
    request.note = shown.checkedNote;
    request.confirmedProposal = shown.proposal;
    return request;
  }

  private static CO_SaveReminder.Result save(CO_PrepareReminder.Result shown) {
    return runSave(new List<CO_SaveReminder.Request>{ toSave(shown) })[0];
  }

  private static Contact createOverdueCustomer(Integer daysOverdue) {
    Contact customer = CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME);
    CO_TestData.createInvoice(customer, 'INV', daysOverdue, 1250);
    return customer;
  }

  private static void assertContains(String text, String expected) {
    Assert.isTrue(
      text.contains(expected),
      'Expected "' + expected + '" in: ' + text
    );
  }

  private static void assertRefused(
    CO_PrepareReminder.Result result,
    String expected
  ) {
    Assert.isFalse(result.isSuccess, 'It should be refused');
    Assert.areEqual('', result.proposal, 'No draft when refused');
    assertContains(result.errorMessage, expected);
  }

  @IsTest
  static void shouldWriteFriendlyDraft_WhenTenDaysLate() {
    createOverdueCustomer(10);
    Test.startTest();
    CO_PrepareReminder.Result result = prepare(
      CO_TestData.ACCOUNT_NAME,
      null,
      null
    );
    Test.stopTest();
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    assertContains(result.proposal, 'Tone: friendly');
    assertContains(result.proposal, 'Dear Example Payer,');
    assertContains(
      result.proposal,
      'Total overdue: ' + CO_TestData.money('1,250.00')
    );
    Assert.areEqual(0, [SELECT COUNT() FROM Task], 'Preparing saves nothing');
  }

  @IsTest
  static void shouldUseSeriousTone_WhenSeventyDaysLate() {
    createOverdueCustomer(70);
    String text = prepare(CO_TestData.ACCOUNT_NAME, '', '').proposal;
    assertContains(text, 'Tone: serious');
    assertContains(text, 'has been unpaid for some time');
  }

  @IsTest
  static void shouldAllowGentlerTone_WhenAsked() {
    createOverdueCustomer(70);
    assertContains(
      prepare(CO_TestData.ACCOUNT_NAME, 'Friendly', null).proposal,
      'Tone: friendly'
    );
  }

  @IsTest
  static void shouldRefuseFirmerTone_WhenAccountIsNotThatLate() {
    createOverdueCustomer(10);
    assertRefused(
      prepare(CO_TestData.ACCOUNT_NAME, 'serious', null),
      'Here it can be friendly.'
    );
  }

  @IsTest
  static void shouldRefuseUnknownTone_WhenAsked() {
    createOverdueCustomer(10);
    assertRefused(
      prepare(CO_TestData.ACCOUNT_NAME, 'threatening', null),
      'friendly, clear or serious'
    );
  }

  @IsTest
  static void shouldLeaveOutDispute_WhenOneInvoiceIsDisputed() {
    Contact customer = createOverdueCustomer(10);
    CO_TestData.createDispute(
      CO_TestData.createInvoice(customer, 'DIS', 20, 777)
    );
    String text = prepare(CO_TestData.ACCOUNT_NAME, null, null).proposal;
    assertContains(
      text,
      'Left out because of a dispute: DIS-1 (' +
        CO_TestData.money('777.00') +
        ').'
    );
    assertContains(text, 'Not included, because we are still looking into');
    assertContains(
      text,
      'Total overdue: ' + CO_TestData.money('1,250.00') + '\n'
    );
  }

  @IsTest
  static void shouldRefuse_WhenEverythingIsDisputed() {
    Contact customer = CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME);
    CO_TestData.createDispute(
      CO_TestData.createInvoice(customer, 'DIS', 20, 777)
    );
    assertRefused(
      prepare(CO_TestData.ACCOUNT_NAME, null, null),
      'Disputed invoices are never put in a reminder'
    );
  }

  @IsTest
  static void shouldRefuse_WhenNothingIsOverdue() {
    Contact customer = CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME);
    CO_TestData.createInvoice(customer, 'FUT', 0, 100);
    assertRefused(
      prepare(CO_TestData.ACCOUNT_NAME, null, null),
      'has no overdue invoices'
    );
  }

  @IsTest
  static void shouldAddNote_WhenItIsHarmless() {
    createOverdueCustomer(10);
    assertContains(
      prepare(
          CO_TestData.ACCOUNT_NAME,
          null,
          'Thank you for the friendly call last week.'
        )
        .proposal,
      '\nThank you for the friendly call last week.\n'
    );
  }

  @IsTest
  static void shouldRefuseNote_WhenItBreaksTheRules() {
    createOverdueCustomer(10);
    for (
      String note : new List<String>{
        'We will take legal action.',
        'We will see you in COURT.',
        'A late fee will be added.',
        'This will hurt your credit rating.',
        'We will suspend your service.',
        'Your account will be cut off.',
        'We can offer a discount.',
        'We will write-off half.',
        'You can pay in instalments.',
        'Send us your card details.',
        'Pay 500 now.',
        'See www.example.com'
      }
    ) {
      assertRefused(
        prepare(CO_TestData.ACCOUNT_NAME, null, note),
        'can\'t be added'
      );
    }
  }

  @IsTest
  static void shouldRefuseNote_WhenItIsTooLong() {
    createOverdueCustomer(10);
    assertRefused(
      prepare(CO_TestData.ACCOUNT_NAME, null, 'a'.repeat(201)),
      'up to 200 characters'
    );
  }

  @IsTest
  static void shouldUseNoForbiddenWords_WhenWritingEachTone() {
    createOverdueCustomer(70);
    for (String tone : new List<String>{ 'friendly', 'clear', 'serious' }) {
      String text = prepare(CO_TestData.ACCOUNT_NAME, tone, null)
        .proposal.toLowerCase();
      for (
        String word : new List<String>{
          'legal',
          'court',
          ' fee',
          'credit',
          'suspend',
          'discount',
          'instalment',
          'interest'
        }
      ) {
        Assert.isFalse(text.contains(word), tone + ' contains ' + word);
      }
    }
  }

  @IsTest
  static void shouldWarnUser_WhenPromiseIsWaiting() {
    Contact customer = createOverdueCustomer(10);
    CO_TestData.createPromise(customer.AccountId, 500, 5, 1250);
    assertContains(
      prepare(CO_TestData.ACCOUNT_NAME, null, null).proposal,
      'Note for you: they promised ' + CO_TestData.money('500.00')
    );
  }

  @IsTest
  static void shouldGreetAccount_WhenInvoicesHaveTwoContacts() {
    Contact customer = createOverdueCustomer(10);
    Contact second = new Contact(
      LastName = 'Second Example',
      AccountId = customer.AccountId
    );
    insert second;
    CO_TestData.createInvoice(second, 'SEC', 10, 10);
    assertContains(
      prepare(CO_TestData.ACCOUNT_NAME, null, null).proposal,
      'Dear ' + CO_TestData.ACCOUNT_NAME + ' accounts team,'
    );
  }

  @IsTest
  static void shouldSaveTask_WhenConfirmed() {
    Contact customer = createOverdueCustomer(10);
    CO_PrepareReminder.Result shown = prepare(
      CO_TestData.ACCOUNT_NAME,
      null,
      null
    );
    Test.startTest();
    CO_SaveReminder.Result result = save(shown);
    Integer emailsSent = Limits.getEmailInvocations();
    Test.stopTest();
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    Assert.areEqual(0, emailsSent, 'Nothing may be sent');
    Task saved = [
      SELECT Id, Subject, Description, WhatId, WhoId, OwnerId, IsClosed
      FROM Task
    ];
    Assert.areEqual(result.taskId, saved.Id, 'The Id of the saved task');
    Assert.areEqual(customer.AccountId, saved.WhatId, 'On the account');
    Assert.areEqual(customer.Id, saved.WhoId, 'For the only contact');
    Assert.areEqual(CO_TestData.getRunner().Id, saved.OwnerId, 'For the user');
    Assert.isFalse(saved.IsClosed, 'It waits for review');
    Assert.isTrue(
      saved.Description.startsWith('DRAFT, NOT SENT.'),
      'It says that it is a draft'
    );
    assertContains(saved.Description, CO_TestData.money('1,250.00'));
  }

  @IsTest
  static void shouldRefuseSecondDraft_WhenOneIsOpen() {
    createOverdueCustomer(10);
    CO_PrepareReminder.Result shown = prepare(
      CO_TestData.ACCOUNT_NAME,
      null,
      null
    );
    save(shown);
    Test.startTest();
    CO_SaveReminder.Result again = save(shown);
    Test.stopTest();
    Assert.isFalse(again.isSuccess, 'One open draft per account');
    assertContains(again.errorMessage, 'already has a reminder draft');
    Assert.areEqual(1, [SELECT COUNT() FROM Task], 'Still one task');
  }

  @IsTest
  static void shouldSaveOnce_WhenSameDraftArrivesTwice() {
    createOverdueCustomer(10);
    CO_SaveReminder.Request request = toSave(
      prepare(CO_TestData.ACCOUNT_NAME, null, null)
    );
    Test.startTest();
    List<CO_SaveReminder.Result> results = runSave(
      new List<CO_SaveReminder.Request>{ request, request }
    );
    Test.stopTest();
    Assert.isTrue(results[0].isSuccess, 'The first is saved');
    Assert.isFalse(results[1].isSuccess, 'The second is refused');
    Assert.areEqual(1, [SELECT COUNT() FROM Task], 'One task');
  }

  @IsTest
  static void shouldSaveNothing_WhenDisputeOpenedAfterwards() {
    Contact customer = CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME);
    CO_TestData.createInvoice(customer, 'INV', 10, 100);
    BL_Invoice__c second = CO_TestData.createInvoice(customer, 'SEC', 10, 50);
    CO_PrepareReminder.Result shown = prepare(
      CO_TestData.ACCOUNT_NAME,
      null,
      null
    );
    CO_TestData.createDispute(second);
    Test.startTest();
    CO_SaveReminder.Result result = save(shown);
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'The draft is out of date');
    assertContains(result.errorMessage, 'have changed since');
    Assert.areEqual(0, [SELECT COUNT() FROM Task], 'Nothing is saved');
  }

  @IsTest
  static void shouldSaveNothing_WhenAccountIsUnknown() {
    CO_SaveReminder.Request request = new CO_SaveReminder.Request();
    request.accountId = 'not an account';
    request.confirmedProposal = 'anything';
    CO_SaveReminder.Result result = runSave(
      new List<CO_SaveReminder.Request>{ request }
    )[0];
    Assert.isFalse(result.isSuccess, 'There is no such account');
    assertContains(result.errorMessage, 'was not saved. No account');
  }

  @IsTest
  static void shouldSaveEach_WhenManyAreConfirmed() {
    List<Contact> customers = CO_TestData.createManyCustomers();
    CO_TestData.createInvoices(customers, 'BULK', 10, 100);
    List<CO_PrepareReminder.Request> requests = new List<CO_PrepareReminder.Request>();
    for (Contact customer : customers) {
      CO_PrepareReminder.Request request = new CO_PrepareReminder.Request();
      request.accountRef = customer.AccountId;
      requests.add(request);
    }
    Test.startTest();
    List<CO_SaveReminder.Request> confirmed = new List<CO_SaveReminder.Request>();
    for (CO_PrepareReminder.Result shown : runPrepare(requests)) {
      confirmed.add(toSave(shown));
    }
    runSave(confirmed);
    Test.stopTest();
    Assert.areEqual(
      CO_TestData.BULK_SIZE,
      [SELECT COUNT() FROM Task],
      'One draft per account'
    );
  }
}
