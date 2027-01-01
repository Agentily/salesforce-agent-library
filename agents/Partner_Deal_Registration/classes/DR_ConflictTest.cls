/**
 * Tests that conflicts with records the agent user can't open are found, and
 * that a partner learns only the outcome.
 */
@IsTest
private class DR_ConflictTest {
  private static final String SECRET = 'Confidential';

  @TestSetup
  static void setUp() {
    DR_TestData.createAll();
  }

  private static DR_CheckDeal.Result checkAsAgent(
    String customerName,
    String domain
  ) {
    DR_TestData.useFixedSettings();
    DR_CheckDeal.Request request = DR_TestData.buildCheck(
      DR_TestData.getContact(DR_TestData.PARTNER).Id
    );
    request.customerName = customerName;
    request.customerDomain = domain;
    DR_CheckDeal.Result result;
    System.runAs(DR_TestData.getAgent()) {
      result = DR_TestData.check(request);
    }
    return result;
  }

  private static void assertOnlyOutcome(DR_CheckDeal.Result result) {
    Assert.isTrue(result.isSuccess, 'Never blocks: ' + result.errorMessage);
    Assert.areEqual(DR_Rules.NEEDS_REVIEW, result.outcome, 'Outcome');
    Assert.isFalse(
      JSON.serialize(result).contains(SECRET),
      'Nothing about the other record'
    );
  }

  @IsTest
  static void shouldNeedReview_WhenOtherPartnerHasRelatedDomain() {
    DR_TestData.createRegistration(
      DR_TestData.OTHER_PARTNER,
      'shop.customer.example',
      'Submitted'
    );
    assertOnlyOutcome(checkAsAgent('Zebulon Fixture', 'customer.example'));
  }

  @IsTest
  static void shouldNeedReview_WhenAccountHasSameWebsite() {
    insert new Account(
      Name = SECRET + ' Holding',
      Website = 'https://www.customer.example/home'
    );
    assertOnlyOutcome(checkAsAgent('Zebulon Fixture', 'customer.example'));
  }

  @IsTest
  static void shouldNeedReview_WhenAccountHasSameName() {
    insert new Account(Name = 'Zebulon-Fixture, Inc.', Description = SECRET);
    assertOnlyOutcome(checkAsAgent('ZEBULON FIXTURE LTD', 'unrelated.example'));
  }

  @IsTest
  static void shouldNeedReview_WhenOnlyOpportunityNamesCustomer() {
    insert new Opportunity(
      Name = SECRET + ' Zebulon Fixture renewal',
      StageName = 'Prospecting',
      CloseDate = Date.today()
    );
    assertOnlyOutcome(checkAsAgent('Zebulon Fixture', 'customer.example'));
  }

  @IsTest
  static void shouldFindNoConflict_WhenRecordsOnlyLookAlike() {
    insert new List<Account>{
      new Account(
        Name = 'Zebulon Fixtures Abroad',
        Website = 'www.mycustomer.example'
      ),
      new Account(Name = 'Other', Website = 'other.co.example')
    };
    insert new Opportunity(
      Name = 'Zebulon Fixture closed',
      StageName = 'Closed Lost',
      CloseDate = Date.today()
    );
    DR_TestData.createRegistration(
      DR_TestData.OTHER_PARTNER,
      'customer.example',
      'Withdrawn'
    );
    Assert.areEqual(
      DR_Rules.NO_CONFLICT,
      checkAsAgent('Zebulon Fixture', 'customer.example').outcome,
      'Different company, or closed'
    );
    Assert.areEqual(
      DR_Rules.NO_CONFLICT,
      checkAsAgent('Zebulon Fixture', 'zebulon.co.example').outcome,
      'Only the country ending is the same'
    );
  }

  @IsTest
  static void shouldTreatWildcardsAsText_WhenInName() {
    insert new Account(Name = 'Unrelated');
    Assert.areEqual(
      DR_Rules.NO_CONFLICT,
      checkAsAgent('U%', 'customer.example').outcome,
      'A percent sign finds nothing'
    );
  }

  @IsTest
  static void shouldKeepReasonInternal_WhenSavedWithConflict() {
    Account existing = new Account(Name = SECRET, Website = DR_TestData.DOMAIN);
    insert existing;
    Opportunity open = new Opportunity(
      Name = SECRET,
      AccountId = existing.Id,
      StageName = 'Prospecting',
      CloseDate = Date.today()
    );
    insert open;
    DR_Deal_Registration__c other = DR_TestData.createRegistration(
      DR_TestData.OTHER_PARTNER,
      DR_TestData.DOMAIN,
      'Approved'
    );
    DR_TestData.useFixedSettings();
    Contact person = DR_TestData.getContact(DR_TestData.PARTNER);
    DR_CheckDeal.Request request = DR_TestData.buildCheck(person.Id);
    DR_SubmitDeal.Result saved;
    DR_MyRegistrations.Result shown;
    Test.startTest();
    System.runAs(DR_TestData.getAgent()) {
      saved = DR_TestData.submit(
        DR_TestData.buildSubmit(request, DR_TestData.check(request).summary)
      );
      shown = DR_TestData.showMine(person.Id, 'all');
    }
    Test.stopTest();
    Assert.areEqual(DR_Rules.NEEDS_REVIEW, saved.outcome, saved.errorMessage);
    DR_Deal_Registration__c registration = [
      SELECT Id
      FROM DR_Deal_Registration__c
      WHERE Name = :saved.reference
    ];
    registration = DR_TestData.getRegistration(registration.Id);
    Assert.areEqual('Needs Review', registration.Status__c, 'Status');
    Assert.areEqual(
      'Automatic check when the deal was submitted:\nOpen registration: ' +
        other.Name +
        '\nExisting account: ' +
        existing.Id +
        '\nOpen opportunity: ' +
        open.Id,
      registration.Channel_Review_Note__c,
      'Staff see the true reason'
    );
    String forPartner = JSON.serialize(saved) + JSON.serialize(shown);
    for (
      String hidden : new List<String>{
        SECRET,
        other.Name,
        existing.Id,
        open.Id,
        'Open registration',
        'Existing account'
      }
    ) {
      Assert.isFalse(forPartner.contains(hidden), 'Leaked: ' + hidden);
    }
  }

  @IsTest
  static void shouldNoteThatNothingWasFound_WhenThereIsNoConflict() {
    DR_TestData.useFixedSettings();
    DR_CheckDeal.Request request = DR_TestData.buildCheck(
      DR_TestData.getContact(DR_TestData.PARTNER).Id
    );
    System.runAs(DR_TestData.getAgent()) {
      DR_TestData.submit(
        DR_TestData.buildSubmit(request, DR_TestData.check(request).summary)
      );
    }
    DR_Deal_Registration__c saved = [
      SELECT Status__c, Channel_Review_Note__c
      FROM DR_Deal_Registration__c
    ];
    Assert.areEqual('Submitted', saved.Status__c, 'Status');
    Assert.isTrue(
      saved.Channel_Review_Note__c.endsWith('Nothing similar found.'),
      'Staff can see that the check ran'
    );
  }

  @IsTest
  static void shouldShortenNote_WhenManyRecordsMatch() {
    List<Account> accounts = new List<Account>();
    for (Integer i = 0; i < 12; i++) {
      accounts.add(
        new Account(Name = 'Branch ' + i, Website = DR_TestData.DOMAIN)
      );
    }
    insert accounts;
    DR_Deal_Registration__c registration = DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Submitted'
    );
    DR_TestData.useFixedSettings();
    Assert.isTrue(
      DR_ConflictGuard.recordOutcome(registration.Id),
      'Needs review'
    );
    Assert.isTrue(
      DR_TestData.getRegistration(registration.Id)
        .Channel_Review_Note__c.endsWith('Existing account: 2 more'),
      'Ten are listed'
    );
  }

  @IsTest
  static void shouldNeedReview_WhenTooManyToCompare() {
    List<Account> accounts = new List<Account>();
    for (Integer i = 0; i < 200; i++) {
      accounts.add(new Account(Name = 'Zebulon Fixture Branch ' + i));
    }
    insert accounts;
    Assert.areEqual(
      DR_Rules.NEEDS_REVIEW,
      checkAsAgent('Zebulon Fixture', 'customer.example').outcome,
      'Not everything was compared, so a person looks'
    );
  }
}
