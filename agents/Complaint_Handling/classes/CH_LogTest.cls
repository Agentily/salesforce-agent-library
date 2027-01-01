/** Tests checking and logging complaints. */
@IsTest
private class CH_LogTest {
  @TestSetup
  static void createRunner() {
    CH_TestData.createRunner();
  }

  // Records are created by the user who starts the tests, because triggers in
  // the org may need more access. The actions run as a user with the packaged one.
  private static List<CH_CheckComplaint.Result> runCheck(
    List<CH_CheckComplaint.Request> requests
  ) {
    List<CH_CheckComplaint.Result> results;
    System.runAs(CH_TestData.getRunner()) {
      results = CH_CheckComplaint.execute(requests);
    }
    return results;
  }

  private static CH_CheckComplaint.Result check(
    CH_CheckComplaint.Request request
  ) {
    return runCheck(new List<CH_CheckComplaint.Request>{ request })[0];
  }

  private static List<CH_LogComplaint.Result> runLog(
    List<CH_LogComplaint.Request> requests
  ) {
    List<CH_LogComplaint.Result> results;
    System.runAs(CH_TestData.getRunner()) {
      results = CH_LogComplaint.execute(requests);
    }
    return results;
  }

  private static CH_LogComplaint.Result log(CH_LogComplaint.Request request) {
    return runLog(new List<CH_LogComplaint.Request>{ request })[0];
  }

  private static void assertRefused(
    CH_CheckComplaint.Request request,
    String expected
  ) {
    CH_CheckComplaint.Result result = check(request);
    Assert.isFalse(result.isSuccess, 'It should be refused: ' + expected);
    Assert.areEqual('', result.summary, 'Nothing to agree to');
    Assert.isTrue(
      result.errorMessage.contains(expected),
      'Expected "' + expected + '" in: ' + result.errorMessage
    );
  }

  @IsTest
  static void shouldListChoices_WhenOptionsAreRead() {
    CH_ComplaintOptions.Request request = new CH_ComplaintOptions.Request();
    request.separator = '; ';
    CH_ComplaintOptions.Result result = CH_ComplaintOptions.execute(
      new List<CH_ComplaintOptions.Request>{ request }
    )[0];
    Assert.isTrue(
      result.today.endsWith(' ' + String.valueOf(Date.today())),
      'Today: ' + result.today
    );
    Assert.isTrue(
      result.categories.contains('Delivery; Billing'),
      'Categories: ' + result.categories
    );
    Assert.isTrue(
      result.channels.startsWith('Phone; Email'),
      'Channels: ' + result.channels
    );
  }

  @IsTest
  static void shouldShowEverything_WhenComplaintIsComplete() {
    CH_TestData.useSettings(3, 20, false, true);
    Contact person = CH_TestData.createCustomer();
    Case related = CH_TestData.createCase(person);
    CH_CheckComplaint.Request request = CH_TestData.askCheck(
      CH_TestData.PERSON_NAME
    );
    request.caseRef = related.CaseNumber;
    Test.startTest();
    CH_CheckComplaint.Result result = check(request);
    Test.stopTest();
    Assert.areEqual(
      'Customer: ' +
        CH_TestData.PERSON_NAME +
        ' (' +
        CH_TestData.ACCOUNT_NAME +
        ')\nCase: ' +
        related.CaseNumber +
        '\nCategory: Delivery\nReceived: ' +
        CH_TextRules.formatDay(Date.today()) +
        ', channel Email\nWhat happened: ' +
        CH_TestData.HAPPENED +
        '\nOutcome wanted: ' +
        CH_TestData.OUTCOME +
        '\nFlag for a person to review soon: No\nAcknowledgement due: ' +
        CH_TextRules.formatDay(Date.today().addDays(3)) +
        '\nFinal response due: ' +
        CH_TextRules.formatDay(Date.today().addDays(20)) +
        '\n' +
        CH_Deadlines.describeSource(),
      result.summary,
      'Error: ' + result.errorMessage
    );
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM CH_Complaint__c],
      'Checking saves nothing'
    );
  }

  @IsTest
  static void shouldFindCustomer_WhenGivenEmailAccountIdOrCase() {
    Contact person = CH_TestData.createCustomer();
    Case related = CH_TestData.createCase(person);
    CH_CheckComplaint.Request byCase = CH_TestData.askCheck('');
    byCase.caseRef = '#' + related.CaseNumber;
    List<CH_CheckComplaint.Result> results = runCheck(
      new List<CH_CheckComplaint.Request>{
        CH_TestData.askCheck(CH_TestData.EMAIL),
        CH_TestData.askCheck(CH_TestData.ACCOUNT_NAME),
        CH_TestData.askCheck(person.Id),
        byCase
      }
    );
    Assert.areEqual(person.Id, results[0].customerId, 'By email');
    Assert.areEqual(person.AccountId, results[1].customerId, 'By account');
    Assert.areEqual(person.Id, results[2].customerId, 'By Id');
    Assert.areEqual(person.Id, results[3].customerId, 'By case');
    Assert.areEqual(related.Id, results[3].caseId, 'The case');
  }

  @IsTest
  static void shouldAskWhichCustomer_WhenSeveralFit() {
    Contact first = CH_TestData.createCustomer();
    CH_TestData.createPerson(
      first.AccountId,
      'Abe',
      'Example-Alder',
      'abe@example.com'
    );
    assertRefused(
      CH_TestData.askCheck('Example-Alder'),
      'More than one customer fits'
    );
  }

  @IsTest
  static void shouldRefuse_WhenCustomerOrCaseIsNotFound() {
    Contact person = CH_TestData.createCustomer();
    assertRefused(
      CH_TestData.askCheck('Nobody Example'),
      'No contact or account'
    );
    assertRefused(CH_TestData.askCheck(''), 'Who complained?');
    assertRefused(
      CH_TestData.askCheck(UserInfo.getUserId()),
      'No contact or account'
    );
    CH_CheckComplaint.Request request = CH_TestData.askCheck(person.Id);
    request.caseRef = '99999999';
    assertRefused(request, 'No case with that number');
  }

  @IsTest
  static void shouldRefuse_WhenCaseBelongsToAnotherCustomer() {
    Contact person = CH_TestData.createCustomer();
    Contact other = CH_TestData.createPerson(
      null,
      'Bo',
      'Example-Birch',
      'bo@example.com'
    );
    CH_CheckComplaint.Request request = CH_TestData.askCheck(other.Id);
    request.caseRef = CH_TestData.createCase(person).CaseNumber;
    assertRefused(request, 'belongs to another customer');
  }

  @IsTest
  static void shouldAsk_WhenDetailIsMissingOrUnknown() {
    Contact person = CH_TestData.createCustomer();
    CH_CheckComplaint.Request request = CH_TestData.askCheck(person.Id);
    request.category = 'Weather';
    assertRefused(request, 'Which category? Choose from: Product');
    request = CH_TestData.askCheck(person.Id);
    request.channel = null;
    assertRefused(request, 'How did the customer complain?');
    request = CH_TestData.askCheck(person.Id);
    request.whatHappened = ' ';
    assertRefused(request, 'What happened');
    request = CH_TestData.askCheck(person.Id);
    request.receivedDate = 'last week';
    assertRefused(request, 'On which day');
  }

  @IsTest
  static void shouldRefuse_WhenReceivedDateIsNotPossible() {
    Contact person = CH_TestData.createCustomer();
    CH_CheckComplaint.Request request = CH_TestData.askCheck(person.Id);
    request.receivedDate = String.valueOf(Date.today().addDays(1));
    assertRefused(request, 'can\'t be in the future');
    request.receivedDate = String.valueOf(Date.today().addDays(-366));
    assertRefused(request, 'more than a year ago');
  }

  @IsTest
  static void shouldRefuse_WhenTextHoldsCardNumberOrGuess() {
    Contact person = CH_TestData.createCustomer();
    CH_CheckComplaint.Request request = CH_TestData.askCheck(person.Id);
    request.whatHappened = 'You charged 4111-1111-1111-1111 twice';
    assertRefused(request, 'card number');
    request.whatHappened = 'Late parcel. She seems depressed.';
    assertRefused(request, 'guess about someone\'s health');
  }

  @IsTest
  static void shouldWarn_WhenCustomerHasOpenComplaint() {
    Contact person = CH_TestData.createCustomer();
    CH_Complaint__c existing = CH_TestData.createComplaint(person, 1, 10);
    CH_CheckComplaint.Result result = check(CH_TestData.askCheck(person.Id));
    Assert.isTrue(result.isSuccess, 'The user may still log it');
    Assert.isTrue(
      result.summary.contains(
        'POSSIBLE DUPLICATE. This customer or case already has: ' +
        existing.Name
      ),
      'Duplicate shown: ' + result.summary
    );
  }

  @IsTest
  static void shouldWarn_WhenCaseHasClosedComplaint() {
    Contact person = CH_TestData.createCustomer();
    Case related = CH_TestData.createCase(person);
    CH_Complaint__c closed = CH_TestData.buildComplaint(person, 1, 10);
    closed.Case__c = related.Id;
    closed.Status__c = 'Closed';
    closed.Final_Response_Sent_Date__c = Date.today();
    insert closed;
    CH_CheckComplaint.Request request = CH_TestData.askCheck(person.Id);
    Assert.isFalse(
      check(request).summary.contains('POSSIBLE DUPLICATE'),
      'A closed complaint alone is no duplicate'
    );
    request.caseRef = related.CaseNumber;
    Assert.isTrue(
      check(request).summary.contains('POSSIBLE DUPLICATE'),
      'The same case is'
    );
  }

  @IsTest
  static void shouldNotWarn_WhenColleagueOfCustomerComplained() {
    Contact person = CH_TestData.createCustomer();
    Contact colleague = CH_TestData.createPerson(
      person.AccountId,
      'Cy',
      'Example-Cedar',
      'cy@example.com'
    );
    CH_TestData.createComplaint(colleague, 1, 10);
    Assert.isFalse(
      check(CH_TestData.askCheck(person.Id))
        .summary.contains('POSSIBLE DUPLICATE'),
      'Another person of the same account'
    );
  }

  @IsTest
  static void shouldSaveWhatWasShown_WhenUserAgreed() {
    CH_TestData.useSettings(3, 20, false, true);
    Contact person = CH_TestData.createCustomer();
    CH_LogComplaint.Result result = log(
      CH_TestData.askLog(check(CH_TestData.askCheck(person.Id)))
    );
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    CH_Complaint__c saved = [
      SELECT
        Name,
        Contact__c,
        Account__c,
        Category__c,
        Status__c,
        What_Happened__c,
        Desired_Outcome__c,
        Acknowledgement_Due_Date__c,
        Final_Response_Due_Date__c,
        Sample_Deadlines__c,
        Needs_Person_Review__c,
        Decision__c
      FROM CH_Complaint__c
    ];
    Assert.areEqual(
      'Logged as ' + saved.Name + '. Nothing was sent to the customer.',
      result.message,
      'The message'
    );
    Assert.areEqual(person.Id, saved.Contact__c, 'Contact');
    Assert.areEqual(person.AccountId, saved.Account__c, 'Account');
    Assert.areEqual('Delivery', saved.Category__c, 'Category');
    Assert.areEqual('New', saved.Status__c, 'Status');
    Assert.areEqual(CH_TestData.HAPPENED, saved.What_Happened__c, 'Words');
    Assert.areEqual(CH_TestData.OUTCOME, saved.Desired_Outcome__c, 'Outcome');
    Assert.areEqual(
      Date.today().addDays(3),
      saved.Acknowledgement_Due_Date__c,
      'Acknowledgement'
    );
    Assert.areEqual(
      Date.today().addDays(20),
      saved.Final_Response_Due_Date__c,
      'Final response'
    );
    Assert.isTrue(saved.Sample_Deadlines__c, 'Sample label');
    Assert.isFalse(saved.Needs_Person_Review__c, 'No flag');
    Assert.isNull(saved.Decision__c, 'The agent decides nothing');
  }

  @IsTest
  static void shouldFlagWithoutReason_WhenReviewIsAsked() {
    Contact person = CH_TestData.createCustomer();
    CH_CheckComplaint.Request request = CH_TestData.askCheck(person.Id);
    request.needsReview = 'yes';
    request.desiredOutcome = null;
    CH_CheckComplaint.Result checked = check(request);
    Assert.isTrue(
      checked.summary.contains('Flag for a person to review soon: Yes'),
      'Shown: ' + checked.summary
    );
    CH_LogComplaint.Result result = log(CH_TestData.askLog(checked));
    Assert.isTrue(
      result.message.contains('please tell your team lead yourself'),
      'Message: ' + result.message
    );
    CH_Complaint__c saved = [
      SELECT Needs_Person_Review__c, Desired_Outcome__c
      FROM CH_Complaint__c
    ];
    Assert.isTrue(saved.Needs_Person_Review__c, 'The flag');
    Assert.areEqual('Not stated', saved.Desired_Outcome__c, 'No guess');
  }

  @IsTest
  static void shouldSaveOnce_WhenSaveRunsTwice() {
    Contact person = CH_TestData.createCustomer();
    CH_LogComplaint.Request request = CH_TestData.askLog(
      check(CH_TestData.askCheck(person.Id))
    );
    log(request);
    CH_LogComplaint.Result second = log(request);
    Assert.isFalse(second.isSuccess, 'The second save');
    Assert.isTrue(
      second.errorMessage.contains('now has another complaint'),
      'Reason: ' + second.errorMessage
    );
    Assert.areEqual(1, [SELECT COUNT() FROM CH_Complaint__c], 'One complaint');
  }

  @IsTest
  static void shouldRefuseSameText_WhenFirstComplaintIsClosed() {
    Contact person = CH_TestData.createCustomer();
    log(CH_TestData.askLog(check(CH_TestData.askCheck(person.Id))));
    CH_Complaint__c first = [SELECT Id FROM CH_Complaint__c];
    first.Status__c = 'Closed';
    first.Final_Response_Sent_Date__c = Date.today();
    update first;
    CH_LogComplaint.Result result = log(
      CH_TestData.askLog(check(CH_TestData.askCheck(person.Id)))
    );
    Assert.isFalse(result.isSuccess, 'The duplicate key stops it');
    Assert.isTrue(
      result.errorMessage.contains('the same complaint is already logged'),
      'Reason: ' + result.errorMessage
    );
  }

  @IsTest
  static void shouldSaveNothing_WhenTextIsNotWhatUserSaw() {
    Contact person = CH_TestData.createCustomer();
    CH_LogComplaint.Request request = CH_TestData.askLog(
      check(CH_TestData.askCheck(person.Id))
    );
    request.whatHappened = 'Something else';
    Assert.isFalse(log(request).isSuccess, 'Changed text');
    Assert.isFalse(
      log(new CH_LogComplaint.Request()).isSuccess,
      'Empty request'
    );
    Assert.areEqual(0, [SELECT COUNT() FROM CH_Complaint__c], 'Nothing saved');
  }

  @IsTest
  static void shouldLogAll_WhenManyAreSent() {
    List<CH_CheckComplaint.Request> checks = new List<CH_CheckComplaint.Request>();
    for (Contact person : CH_TestData.createManyPeople()) {
      checks.add(CH_TestData.askCheck(person.Id));
    }
    List<CH_LogComplaint.Request> logs = new List<CH_LogComplaint.Request>();
    for (CH_CheckComplaint.Result checked : runCheck(checks)) {
      logs.add(CH_TestData.askLog(checked));
    }
    // The same complaint again, in the same call.
    logs.add(logs[0]);
    Test.startTest();
    List<CH_LogComplaint.Result> results = runLog(logs);
    Test.stopTest();
    Assert.areEqual(
      CH_TestData.BULK_SIZE,
      [SELECT COUNT() FROM CH_Complaint__c],
      'One for each customer. First error: ' + results[0].errorMessage
    );
    Assert.isTrue(
      results[CH_TestData.BULK_SIZE]
        .errorMessage.contains('already being logged'),
      'The repeat is refused'
    );
  }

  @IsTest
  static void shouldStop_WhenSettingsAreNotValid() {
    Contact person = CH_TestData.createCustomer();
    CH_LogComplaint.Request request = CH_TestData.askLog(
      check(CH_TestData.askCheck(person.Id))
    );
    CH_TestData.useSettings(9, 1, true, true);
    assertRefused(CH_TestData.askCheck(person.Id), 'deadline settings');
    Assert.isTrue(
      log(request).errorMessage.contains('deadline settings'),
      'No complaint without due dates'
    );
  }
}
