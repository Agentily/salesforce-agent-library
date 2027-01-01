/** Tests opening claims, duplicates, and what a policyholder can see. */
@isTest
private with sharing class CI_ClaimTest {
  private static final Integer BULK_SIZE = 251;
  private static final Date TODAY = CI_TestData.TODAY;

  @TestSetup
  static void createRecords() {
    List<Contact> contacts = CI_TestData.createContacts(2);
    insert new List<CI_Policy__c>{
      CI_TestData.buildPolicy(contacts[0].Id, CI_TestData.POLICY_NUMBER),
      CI_TestData.buildPolicy(contacts[1].Id, CI_TestData.OTHER_POLICY_NUMBER)
    };
  }

  private static Id getContactId(Integer position) {
    String lastName = 'Example-' + position;
    return [SELECT Id FROM Contact WHERE LastName = :lastName LIMIT 1].Id;
  }

  private static CI_CheckClaim.Request buildRequest() {
    CI_TestData.useLossTypes();
    return CI_TestData.buildCheck(getContactId(0));
  }

  @isTest
  static void shouldOpenClaimWithReference_WhenCustomerAgreed() {
    CI_CheckClaim.Request request = buildRequest();

    Test.startTest();
    CI_OpenClaim.Result result = CI_TestData.open(request);
    Test.stopTest();

    Assert.areEqual('', result.errorMessage, 'No reason is expected');
    CI_Claim__c claim = [
      SELECT
        Name,
        Contact__c,
        Policy__r.Name,
        Loss_Type__c,
        Loss_Date__c,
        Loss_Location__c,
        What_Happened__c,
        Someone_Hurt__c,
        Urgent__c,
        Outside_Policy_Dates__c,
        Status__c
      FROM CI_Claim__c
    ];
    Assert.areEqual(claim.Name, result.claimNumber, 'Wrong reference');
    Assert.areEqual(
      'The claim is open. Its reference is ' +
        claim.Name +
        '. A person will review it. This records your report and is not a decision.',
      result.message,
      'Wrong message'
    );
    Assert.areEqual(
      '- Police reference\n- Receipts',
      result.documents,
      'Wrong document list'
    );
    Assert.areEqual(request.contactId, claim.Contact__c, 'Wrong contact');
    Assert.areEqual('P-1001', claim.Policy__r.Name, 'Wrong policy');
    Assert.areEqual('Theft', claim.Loss_Type__c, 'Wrong type');
    Assert.areEqual(TODAY.addDays(-1), claim.Loss_Date__c, 'Wrong day');
    Assert.areEqual('Example Street', claim.Loss_Location__c, 'Wrong place');
    Assert.areEqual(
      'My bicycle was taken from the shed.',
      claim.What_Happened__c,
      'Wrong description'
    );
    Assert.areEqual('No', claim.Someone_Hurt__c, 'Wrong injury answer');
    Assert.isFalse(claim.Urgent__c, 'Not urgent');
    Assert.isFalse(claim.Outside_Policy_Dates__c, 'Inside the period');
    Assert.areEqual('Reported', claim.Status__c, 'Wrong status');
  }

  @isTest
  static void shouldSaveBothFlags_WhenUrgentAndOutsideDates() {
    CI_CheckClaim.Request request = buildRequest();
    request.someoneHurt = 'yes';
    request.lossDate = String.valueOf(TODAY.addDays(-300));

    Test.startTest();
    CI_OpenClaim.Result result = CI_TestData.open(request);
    Test.stopTest();

    Assert.isTrue(
      result.message.contains(
        'It is marked urgent for a person. It is flagged because the date is outside the policy dates on record.'
      ),
      'Both flags should be reported: ' + result.message
    );
    CI_Claim__c claim = [
      SELECT Urgent__c, Outside_Policy_Dates__c
      FROM CI_Claim__c
    ];
    Assert.isTrue(claim.Urgent__c, 'Should be urgent');
    Assert.isTrue(claim.Outside_Policy_Dates__c, 'Should be flagged');
  }

  @isTest
  static void shouldNotOpen_WhenTextDiffersFromWhatWasAgreed() {
    CI_CheckClaim.Request request = buildRequest();
    String summary = CI_TestData.check(request).summary;
    request.whatHappened = 'Something else';

    Test.startTest();
    CI_OpenClaim.Result result = CI_OpenClaim.execute(
      new List<CI_OpenClaim.Request>{ CI_TestData.buildOpen(request, summary) }
    )[0];
    Test.stopTest();

    Assert.isFalse(result.isSuccess, 'Nothing should be opened');
    Assert.areEqual(
      'The claim was not opened. Something changed since you agreed. Please check the details again.',
      result.errorMessage,
      'Wrong reason'
    );
    Assert.areEqual(0, [SELECT COUNT() FROM CI_Claim__c], 'No claim expected');
  }

  @isTest
  static void shouldNotOpen_WhenPolicyBelongsToSomeoneElse() {
    CI_CheckClaim.Request request = buildRequest();
    request.policyNumber = CI_TestData.OTHER_POLICY_NUMBER;

    Test.startTest();
    CI_OpenClaim.Result result = CI_TestData.open(request);
    Test.stopTest();

    Assert.areEqual(
      'The claim was not opened. ' + CI_ClaimChecker.NO_POLICY,
      result.errorMessage,
      'Wrong reason'
    );
    Assert.areEqual(0, [SELECT COUNT() FROM CI_Claim__c], 'No claim expected');
  }

  @isTest
  static void shouldGiveExistingReference_WhenReportedTwice() {
    CI_CheckClaim.Request request = buildRequest();
    String summary = CI_TestData.check(request).summary;
    String firstNumber = CI_TestData.open(request).claimNumber;

    Test.startTest();
    CI_OpenClaim.Result result = CI_OpenClaim.execute(
      new List<CI_OpenClaim.Request>{ CI_TestData.buildOpen(request, summary) }
    )[0];
    Test.stopTest();

    Assert.isFalse(result.isSuccess, 'The second claim should be refused');
    Assert.isTrue(
      result.errorMessage.contains('already reported as claim ' + firstNumber),
      'The first reference should be given: ' + result.errorMessage
    );
    Assert.areEqual(1, [SELECT COUNT() FROM CI_Claim__c], 'One claim only');
  }

  @isTest
  static void shouldHideReference_WhenSomeoneElseReportedIt() {
    CI_CheckClaim.Request request = buildRequest();
    CI_Claim__c existing = new CI_Claim__c(
      Policy__c = [SELECT Id FROM CI_Policy__c WHERE Name = 'P-1001']
      .Id,
      Contact__c = getContactId(1),
      Loss_Type__c = 'Theft',
      Loss_Date__c = TODAY.addDays(-1),
      Someone_Hurt__c = 'No',
      Status__c = 'Closed'
    );
    insert existing;
    String existingNumber = [SELECT Name FROM CI_Claim__c].Name;

    Test.startTest();
    CI_CheckClaim.Result result = CI_TestData.check(request);
    Test.stopTest();

    Assert.isTrue(
      result.errorMessage.startsWith('This loss is already reported.'),
      'It is still a duplicate: ' + result.errorMessage
    );
    Assert.isFalse(
      result.errorMessage.contains(existingNumber),
      'Another person\'s reference must stay hidden'
    );
  }

  @isTest
  static void shouldOpenAnother_WhenTypeOrDayDiffers() {
    CI_CheckClaim.Request request = buildRequest();
    CI_TestData.open(request);

    Test.startTest();
    request.lossType = 'Fire';
    CI_OpenClaim.Result otherType = CI_TestData.open(request);
    request.lossType = 'Theft';
    request.lossDate = String.valueOf(TODAY.addDays(-2));
    CI_OpenClaim.Result otherDay = CI_TestData.open(request);
    Test.stopTest();

    Assert.isTrue(otherType.isSuccess, 'Another type is another loss');
    Assert.isTrue(otherDay.isSuccess, 'Another day is another loss');
    Assert.areEqual(
      CI_LossTypes.NO_LIST,
      otherType.documents,
      'Must say when there is no document list'
    );
  }

  @isTest
  static void shouldOpenOne_WhenSameLossIsTwiceInOneCall() {
    CI_CheckClaim.Request request = buildRequest();
    CI_OpenClaim.Request opening = CI_TestData.buildOpen(
      request,
      CI_TestData.check(request).summary
    );

    Test.startTest();
    List<CI_OpenClaim.Result> results = CI_OpenClaim.execute(
      new List<CI_OpenClaim.Request>{ opening, opening }
    );
    Test.stopTest();

    Assert.isTrue(results[0].isSuccess, 'The first should be opened');
    Assert.areEqual(
      'The claim was not opened. The same loss is already being reported.',
      results[1].errorMessage,
      'The second should be refused'
    );
    Assert.areEqual(1, [SELECT COUNT() FROM CI_Claim__c], 'One claim only');
  }

  @isTest
  static void shouldSaveNothing_WhenSalesforceRefusesTheClaim() {
    CI_TestData.useLossTypes();
    CI_LossTypes.types[0].MasterLabel = 'x'.repeat(256);
    CI_CheckClaim.Request request = CI_TestData.buildCheck(getContactId(0));
    request.lossType = 'x'.repeat(256);

    Test.startTest();
    CI_OpenClaim.Result result = CI_TestData.open(request);
    Test.stopTest();

    Assert.isFalse(result.isSuccess, 'The save should fail');
    Assert.areEqual(
      'The claim was not opened. ' + CI_TextRules.TRY_LATER,
      result.errorMessage,
      'No internal error may be shown'
    );
  }

  @isTest
  static void shouldShowOnlyOwnRecords_WhenCustomerAsks() {
    CI_CheckClaim.Request request = buildRequest();
    String claimNumber = CI_TestData.open(request).claimNumber;

    Test.startTest();
    CI_GetMyInsurance.Result mine = CI_TestData.getInsurance(getContactId(0));
    CI_GetMyInsurance.Result other = CI_TestData.getInsurance(getContactId(1));
    Test.stopTest();

    Assert.areEqual(
      '- Policy P-1001: Home, Example flat, from ' +
        CI_TextRules.formatDay(TODAY.addDays(-100)) +
        ' to ' +
        CI_TextRules.formatDay(TODAY.addDays(100)),
      mine.policies,
      'Only the own policy'
    );
    Assert.areEqual(
      '- Claim ' +
        claimNumber +
        ': Theft on ' +
        CI_TextRules.formatDay(TODAY.addDays(-1)) +
        ', policy P-1001, reported on ' +
        CI_TextRules.formatDay(TODAY) +
        ', status: Reported',
      mine.claims,
      'Only the own claim'
    );
    Assert.areEqual('Theft, Fire', mine.lossTypes, 'Wrong types');
    Assert.areEqual(
      'Theft:\n- Police reference\n- Receipts\nFire:\n' + CI_LossTypes.NO_LIST,
      mine.documentLists,
      'Wrong document lists'
    );
    Assert.isTrue(
      mine.today.endsWith('(' + String.valueOf(TODAY) + ')'),
      'Today should be given: ' + mine.today
    );
    Assert.isFalse(
      other.policies.contains('P-1001'),
      'Another customer\'s policy must stay hidden'
    );
    Assert.areEqual(
      'No claims found for this customer.',
      other.claims,
      'Another customer\'s claim must stay hidden'
    );
  }

  @isTest
  static void shouldSayHowManyAreLeftOut_WhenListIsLong() {
    Id contactId = getContactId(0);
    List<CI_Policy__c> policies = new List<CI_Policy__c>();
    for (Integer i = 0; i < 20; i++) {
      policies.add(CI_TestData.buildPolicy(contactId, 'EXTRA-' + i));
    }
    insert policies;

    Test.startTest();
    CI_GetMyInsurance.Result result = CI_TestData.getInsurance(contactId);
    Test.stopTest();

    Assert.isTrue(
      result.policies.endsWith('Only the latest 20 of 21 policies are listed.'),
      'The customer must know that the list is cut: ' + result.policies
    );
  }

  @isTest
  static void shouldHaveNoPolicies_WhenContactHasNone() {
    Contact newcomer = new Contact(LastName = 'Newcomer');
    insert newcomer;

    Test.startTest();
    CI_GetMyInsurance.Result result = CI_TestData.getInsurance(newcomer.Id);
    Test.stopTest();

    Assert.isTrue(result.isSuccess, 'The search itself worked');
    Assert.isFalse(result.hasPolicies, 'There is no policy');
  }

  @isTest
  static void shouldAnswerNotFoundWithoutQuery_WhenContactIdIsNotValid() {
    Test.startTest();
    CI_GetMyInsurance.Result blank = CI_TestData.getInsurance(null);
    CI_GetMyInsurance.Result wrongType = CI_TestData.getInsurance(
      UserInfo.getUserId()
    );
    Integer queriesUsed = Limits.getQueries();
    Test.stopTest();

    Assert.areEqual(0, queriesUsed, 'No query should run');
    Assert.areEqual(
      'No insurance was found for you.',
      blank.errorMessage,
      'A missing Id is not found'
    );
    Assert.areEqual(
      'No insurance was found for you.',
      wrongType.errorMessage,
      'An Id of something else is not found'
    );
  }

  @isTest
  static void shouldStayWithinLimits_WhenManyClaimsAreOpenedAtOnce() {
    CI_TestData.useLossTypes();
    List<Contact> contacts = new List<Contact>();
    for (Integer i = 0; i < BULK_SIZE; i++) {
      contacts.add(new Contact(LastName = 'Bulk-' + i));
    }
    insert contacts;
    List<CI_Policy__c> policies = new List<CI_Policy__c>();
    List<CI_CheckClaim.Request> checks = new List<CI_CheckClaim.Request>();
    List<CI_GetMyInsurance.Request> views = new List<CI_GetMyInsurance.Request>();
    for (Contact person : contacts) {
      policies.add(
        CI_TestData.buildPolicy(person.Id, CI_TestData.POLICY_NUMBER)
      );
      checks.add(CI_TestData.buildCheck(person.Id));
      CI_GetMyInsurance.Request view = new CI_GetMyInsurance.Request();
      view.contactId = person.Id;
      views.add(view);
    }
    insert policies;

    Test.startTest();
    List<CI_CheckClaim.Result> checked = CI_CheckClaim.execute(checks);
    List<CI_OpenClaim.Request> openings = new List<CI_OpenClaim.Request>();
    for (Integer i = 0; i < BULK_SIZE; i++) {
      openings.add(CI_TestData.buildOpen(checks[i], checked[i].summary));
    }
    List<CI_OpenClaim.Result> opened = CI_OpenClaim.execute(openings);
    List<CI_GetMyInsurance.Result> shown = CI_GetMyInsurance.execute(views);
    Test.stopTest();

    Assert.areEqual(
      BULK_SIZE,
      [SELECT COUNT() FROM CI_Claim__c],
      'Every claim should be saved'
    );
    Assert.isTrue(
      shown[BULK_SIZE - 1].claims.contains(opened[BULK_SIZE - 1].claimNumber),
      'Results must be in the same order as the requests'
    );
  }
}
