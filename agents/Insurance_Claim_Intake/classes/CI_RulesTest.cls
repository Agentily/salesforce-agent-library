/** Tests the rules for a first report: what is refused, flagged, removed and shown. */
@isTest
private with sharing class CI_RulesTest {
  private static final Date TODAY = CI_TestData.TODAY;

  @TestSetup
  static void createRecords() {
    List<Contact> contacts = CI_TestData.createContacts(2);
    insert new List<CI_Policy__c>{
      CI_TestData.buildPolicy(contacts[0].Id, CI_TestData.POLICY_NUMBER),
      CI_TestData.buildPolicy(contacts[1].Id, CI_TestData.OTHER_POLICY_NUMBER)
    };
  }

  private static CI_CheckClaim.Request buildRequest() {
    CI_TestData.useLossTypes();
    return CI_TestData.buildCheck(
      [SELECT Id FROM Contact WHERE LastName = 'Example-0' LIMIT 1].Id
    );
  }

  private static void assertRefused(
    CI_CheckClaim.Request request,
    String expected
  ) {
    Test.startTest();
    CI_CheckClaim.Result result = CI_TestData.check(request);
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'The report should be refused');
    Assert.areEqual(expected, result.errorMessage, 'Wrong reason');
    Assert.areEqual('', result.summary, 'Nothing to confirm is expected');
  }

  @isTest
  static void shouldShowEveryDetail_WhenReportIsComplete() {
    CI_CheckClaim.Request request = buildRequest();
    request.outsideReference = ' REF  55 ';

    Test.startTest();
    CI_CheckClaim.Result result = CI_TestData.check(request);
    Test.stopTest();

    Assert.areEqual('', result.errorMessage, 'No reason is expected');
    Assert.isTrue(result.isSuccess, 'The report should pass');
    Assert.areEqual(
      'Policy: P-1001, Home\n' +
        'Type of loss: Theft\n' +
        'Date of loss: ' +
        CI_TextRules.formatLongDay(TODAY.addDays(-1)) +
        '\nWhere: Example Street\n' +
        'What happened: My bicycle was taken from the shed.\n' +
        'Anyone hurt: No\n' +
        'Police or other reference: REF 55',
      result.summary,
      'The customer must see every value'
    );
    Assert.areEqual('Theft', result.checkedType, 'Exact type expected');
    Assert.isFalse(result.isUrgent, 'Nobody was hurt');
  }

  @isTest
  static void shouldMarkUrgent_WhenSomeoneWasHurt() {
    CI_CheckClaim.Request request = buildRequest();
    request.someoneHurt = 'Yes';

    Test.startTest();
    CI_CheckClaim.Result result = CI_TestData.check(request);
    Test.stopTest();

    Assert.isTrue(result.isUrgent, 'An injury makes the claim urgent');
    Assert.isTrue(
      result.summary.contains('Marked urgent for a person: Yes'),
      'The customer must see the flag'
    );
  }

  @isTest
  static void shouldMarkUrgent_WhenSomeoneMayBeInDanger() {
    CI_CheckClaim.Request request = buildRequest();
    request.inDanger = 'yes';

    Test.startTest();
    CI_CheckClaim.Result result = CI_TestData.check(request);
    Test.stopTest();

    Assert.isTrue(result.isUrgent, 'Danger makes the claim urgent');
    Assert.areEqual('No', result.checkedHurt, 'Danger is not an injury');
  }

  @isTest
  static void shouldFlagButAccept_WhenDateIsOutsidePolicy() {
    CI_CheckClaim.Request request = buildRequest();
    request.lossDate = String.valueOf(TODAY.addDays(-101));

    Test.startTest();
    CI_CheckClaim.Result result = CI_TestData.check(request);
    Test.stopTest();

    Assert.isTrue(result.isSuccess, 'The customer may still report it');
    Assert.isTrue(
      result.summary.contains('outside the policy dates on record'),
      'The customer must see the flag'
    );
  }

  @isTest
  static void shouldNotFlag_WhenLossIsOnFirstDayOfPolicy() {
    CI_CheckClaim.Request request = buildRequest();
    request.lossDate = String.valueOf(TODAY.addDays(-100));

    Test.startTest();
    CI_CheckClaim.Result result = CI_TestData.check(request);
    Test.stopTest();

    Assert.isTrue(result.isSuccess, 'The report should pass');
    Assert.isFalse(
      result.summary.contains('outside the policy dates'),
      'The first day belongs to the policy'
    );
  }

  @isTest
  static void shouldUsePeriodOfLoss_WhenPolicyWasRenewed() {
    CI_CheckClaim.Request request = buildRequest();
    CI_Policy__c earlier = CI_TestData.buildPolicy(
      request.contactId,
      CI_TestData.POLICY_NUMBER
    );
    earlier.Policy_Type__c = 'Travel';
    earlier.Start_Date__c = TODAY.addDays(-465);
    earlier.End_Date__c = TODAY.addDays(-101);
    insert earlier;
    request.lossDate = String.valueOf(TODAY.addDays(-200));

    Test.startTest();
    CI_CheckClaim.Result result = CI_TestData.check(request);
    Test.stopTest();

    Assert.isTrue(
      result.summary.contains('P-1001, Travel'),
      'The record for the loss date should be used'
    );
    Assert.isFalse(
      result.summary.contains('outside the policy dates'),
      'The loss is inside the earlier period'
    );
  }

  @isTest
  static void shouldRefuse_WhenDateIsInFuture() {
    CI_CheckClaim.Request request = buildRequest();
    request.lossDate = String.valueOf(TODAY.addDays(1));
    assertRefused(
      request,
      'The date of the loss can\'t be in the future. Please check the date.'
    );
  }

  @isTest
  static void shouldAccept_WhenDateIsToday() {
    CI_CheckClaim.Request request = buildRequest();
    request.lossDate = String.valueOf(TODAY);

    Test.startTest();
    CI_CheckClaim.Result result = CI_TestData.check(request);
    Test.stopTest();

    Assert.isTrue(result.isSuccess, 'A loss today can be reported');
  }

  @isTest
  static void shouldRefuse_WhenDateIsNotReal() {
    CI_CheckClaim.Request request = buildRequest();
    request.lossDate = '2026-02-30';
    assertRefused(
      request,
      'The date of the loss is not clear. Please give the day, month and year.'
    );
  }

  @isTest
  static void shouldRefuseTheSameWay_WhenPolicyBelongsToSomeoneElse() {
    CI_CheckClaim.Request request = buildRequest();
    request.policyNumber = CI_TestData.OTHER_POLICY_NUMBER;
    assertRefused(request, CI_ClaimChecker.NO_POLICY);
  }

  @isTest
  static void shouldRefuseTheSameWay_WhenPolicyDoesNotExist() {
    CI_CheckClaim.Request request = buildRequest();
    request.policyNumber = 'P-9999';
    assertRefused(request, CI_ClaimChecker.NO_POLICY);
  }

  @isTest
  static void shouldRefuse_WhenPolicyIsMissing() {
    CI_CheckClaim.Request request = buildRequest();
    request.policyNumber = null;
    assertRefused(
      request,
      'The policy is missing. Which policy is this about?'
    );
  }

  @isTest
  static void shouldNameTheChoices_WhenLossTypeIsUnknown() {
    CI_CheckClaim.Request request = buildRequest();
    request.lossType = 'Meteor';
    assertRefused(
      request,
      'The type of loss must be one of these: Theft, Fire.'
    );
  }

  @isTest
  static void shouldRefuse_WhenInjuryAnswerIsMissing() {
    CI_CheckClaim.Request request = buildRequest();
    request.someoneHurt = '';
    assertRefused(
      request,
      'It is not clear whether anyone was hurt. Please answer yes, no or not known.'
    );
  }

  @isTest
  static void shouldRefuse_WhenPlaceIsMissing() {
    CI_CheckClaim.Request request = buildRequest();
    request.lossPlace = ' ';
    assertRefused(request, 'The place is missing. Where did it happen?');
  }

  @isTest
  static void shouldRefuse_WhenDescriptionIsMissing() {
    CI_CheckClaim.Request request = buildRequest();
    request.whatHappened = null;
    assertRefused(request, 'A short description is missing. What happened?');
  }

  @isTest
  static void shouldRefuse_WhenPlaceIsTooLong() {
    CI_CheckClaim.Request request = buildRequest();
    request.lossPlace = 'a'.repeat(256);
    assertRefused(
      request,
      'The place is too long. Please keep it under 255 characters.'
    );
  }

  @isTest
  static void shouldRefuse_WhenDescriptionIsTooLong() {
    CI_CheckClaim.Request request = buildRequest();
    request.whatHappened = 'a'.repeat(3001);
    assertRefused(
      request,
      'The description is too long. Please keep it under 3000 characters.'
    );
  }

  @isTest
  static void shouldRefuse_WhenReferenceIsTooLong() {
    CI_CheckClaim.Request request = buildRequest();
    request.outsideReference = 'a'.repeat(81);
    assertRefused(
      request,
      'The reference is too long. Please keep it under 80 characters.'
    );
  }

  @isTest
  static void shouldRemoveHealthDetails_WhenTextContainsThem() {
    Test.startTest();
    String result = CI_TextRules.redact(
      'We crashed. My son broke his left arm and has a concussion.'
    );
    Test.stopTest();
    Assert.areEqual(
      'We crashed. My son [health detail removed] and has a [health detail removed].',
      result,
      'Only the health details should go'
    );
  }

  @isTest
  static void shouldKeepText_WhenNothingIsAboutHealth() {
    String text = 'The fence broke and hit the back of the car at 18:30.';
    Assert.areEqual(
      text,
      CI_TextRules.redact(text),
      'Ordinary words should stay'
    );
  }

  @isTest
  static void shouldKeepDamage_WhenItNamesTheBackOfSomething() {
    String text = 'Thieves broke my back window and broke our back door.';
    Assert.areEqual(
      text,
      CI_TextRules.redact(text),
      'Damage to a back window or door is not a health detail'
    );
  }

  @isTest
  static void shouldRemoveCardNumber_WhenTextContainsOne() {
    Assert.areEqual(
      'Paid with [number removed] then',
      CI_TextRules.redact('Paid with 4111 1111 1111 1111 then'),
      'A card number must not be saved'
    );
  }

  @isTest
  static void shouldWriteDayInWords_WhenDateIsKnown() {
    Assert.areEqual(
      'Friday 1 January 2027',
      CI_TextRules.formatLongDay(Date.newInstance(2027, 1, 1)),
      'Wrong weekday or wording'
    );
    Assert.areEqual(
      'Sunday 31 December 2023',
      CI_TextRules.formatLongDay(Date.newInstance(2023, 12, 31)),
      'Days before the reference day must work too'
    );
  }
}
