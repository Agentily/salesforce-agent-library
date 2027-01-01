/** Tests for the lead action of Website_Lead_Concierge. */
@IsTest
private class WL_LeadTest {
  private static final Integer BULK_SIZE = 251;

  @TestSetup
  static void setup() {
    insert new Lead(
      LastName = 'Original',
      Company = 'Original Ltd',
      Email = 'known@example.com'
    );
    insert new Contact(LastName = 'Known', Email = 'contact@example.com');
  }

  private static WL_GetStatus.Result getStatus() {
    return WL_GetStatus.execute(
      new List<WL_GetStatus.Request>{ new WL_GetStatus.Request() }
    )[0];
  }

  // ---- Saving ----

  @IsTest
  static void shouldCreateLeadAndConsentRecord_WhenConfirmed() {
    WL_TestData.configure();
    Test.startTest();
    WL_SaveLead.Result result = WL_TestData.saveLead(
      WL_TestData.buildSaveRequest('New@Example.com')
    );
    Test.stopTest();
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Assert.areEqual(64, result.bookingKey.length(), 'A random key is returned');
    Lead created = [
      SELECT FirstName, LastName, Company, OwnerId, Description
      FROM Lead
      WHERE Email = 'new@example.com'
    ];
    Assert.areEqual('Test van', created.FirstName, 'First name');
    Assert.areEqual('Visitor', created.LastName, 'Last name');
    Assert.areEqual('Example & Co. (Test)', created.Company, 'Company');
    Assert.areEqual(UserInfo.getUserId(), created.OwnerId, 'Configured owner');
    Assert.isTrue(
      created.Description.endsWith(
        'Need: Planning bvisits/b\nCompany size: about 40'
      ),
      'Answers without markup, and no blank ones: ' + created.Description
    );
    WL_Enquiry__c enquiry = [
      SELECT Lead__c, Status__c, Consent_Wording__c, Consent_Given_At__c
      FROM WL_Enquiry__c
    ];
    Assert.areEqual(created.Id, enquiry.Lead__c, 'Enquiry points to the lead');
    Assert.areEqual('Lead created', enquiry.Status__c, 'Status');
    Assert.areEqual(
      WL_TestData.CONSENT,
      enquiry.Consent_Wording__c,
      'The wording agreed to is kept'
    );
    Assert.isNotNull(enquiry.Consent_Given_At__c, 'And when');
  }

  @IsTest
  static void shouldReplyTheSame_WhenEmailIsKnown() {
    WL_TestData.configure();
    WL_SaveLead.Result fresh = WL_TestData.saveLead(
      WL_TestData.buildSaveRequest('fresh@example.com')
    );
    for (
      String email : new List<String>{
        'known@example.com',
        'contact@example.com'
      }
    ) {
      WL_SaveLead.Result known = WL_TestData.saveLead(
        WL_TestData.buildSaveRequest(email)
      );
      Assert.areEqual(fresh.isSuccess, known.isSuccess, 'Same for ' + email);
      Assert.areEqual(fresh.message, known.message, 'Same for ' + email);
      Assert.areEqual(
        fresh.errorMessage,
        known.errorMessage,
        'Same for ' + email
      );
      Assert.areEqual(
        fresh.bookingKey.length(),
        known.bookingKey.length(),
        'Same for ' + email
      );
    }
    Assert.areEqual(
      2,
      [SELECT COUNT() FROM WL_Enquiry__c WHERE Possible_Duplicate__c = TRUE],
      'Staff can see both possible duplicates'
    );
  }

  @IsTest
  static void shouldNotChangeExistingLead_WhenEmailIsKnown() {
    WL_TestData.configure();
    WL_TestData.saveLead(WL_TestData.buildSaveRequest('known@example.com'));
    Lead original = [
      SELECT Company, Description
      FROM Lead
      WHERE LastName = 'Original'
    ];
    Assert.areEqual('Original Ltd', original.Company, 'Not overwritten');
    Assert.isNull(original.Description, 'Not overwritten');
  }

  @IsTest
  static void shouldKeepDetailsForReview_WhenLeadIsBlocked() {
    WL_TestData.configure();
    // Too long for the field, so the insert fails as it would on a blocking rule.
    WL_Rules.setting.Lead_Source__c = 'x'.repeat(300);
    WL_SaveLead.Result result = WL_TestData.saveLead(
      WL_TestData.buildSaveRequest('blocked@example.com')
    );
    Assert.areEqual(
      WL_SaveLead.THANKS,
      result.message,
      'The visitor cannot tell'
    );
    WL_Enquiry__c enquiry = [
      SELECT Status__c, Lead__c, Details__c, Review_Reason__c
      FROM WL_Enquiry__c
    ];
    Assert.areEqual('Needs review', enquiry.Status__c, 'Status');
    Assert.isNull(enquiry.Lead__c, 'There is no lead');
    Assert.isTrue(
      enquiry.Details__c.contains('Email: blocked@example.com'),
      'The details are kept'
    );
    Assert.isNotNull(enquiry.Review_Reason__c, 'The reason is kept');
  }

  @IsTest
  static void shouldRefuse_WhenConsentWasNotShown() {
    WL_TestData.configure();
    WL_SaveLead.Request request = WL_TestData.buildSaveRequest('a@example.com');
    request.consentShown = 'Something else';
    WL_SaveLead.Result result = WL_TestData.saveLead(request);
    Assert.areEqual(
      'The consent wording needs to be shown and agreed to first.',
      result.errorMessage,
      'The reason is given'
    );
    Assert.areEqual(0, [SELECT COUNT() FROM WL_Enquiry__c], 'Nothing is saved');
  }

  @IsTest
  static void shouldCheckAgain_WhenSaving() {
    WL_TestData.configure();
    Assert.isFalse(
      WL_TestData.saveLead(WL_TestData.buildSaveRequest('not an email'))
        .isSuccess,
      'The save does not trust earlier checks'
    );
  }

  @IsTest
  static void shouldRefuse_WhenDailyLimitIsReached() {
    WL_TestData.configure();
    WL_Rules.fixedNow = Datetime.now();
    WL_Rules.setting.Max_Leads_Per_Day__c = 1;
    WL_TestData.createEnquiry('one@example.com');
    WL_SaveLead.Result result = WL_TestData.saveLead(
      WL_TestData.buildSaveRequest('two@example.com')
    );
    Assert.areEqual(
      'Contact details cannot be taken right now. Nothing was saved.',
      result.errorMessage,
      'The reason is given'
    );
    Assert.areEqual('', result.bookingKey, 'No key without a save');
    Assert.isFalse(getStatus().detailsOpen, 'The agent stops asking');
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM Lead WHERE Email = 'two@example.com'],
      'Nothing is saved'
    );
  }

  @IsTest
  static void shouldSaveAgain_WhenEarlierLeadsAreADayOld() {
    WL_TestData.configure();
    WL_Rules.setting.Max_Leads_Per_Day__c = 1;
    WL_TestData.createEnquiry('one@example.com');
    // The fixed time is years after the first enquiry.
    Assert.isTrue(
      WL_TestData.saveLead(WL_TestData.buildSaveRequest('two@example.com'))
        .isSuccess,
      'The limit covers the last 24 hours only'
    );
  }

  @IsTest
  static void shouldKeepFirstLead_WhenSessionSavesTwice() {
    WL_TestData.configure();
    // Looked up by name, so this compiles in orgs without Messaging.
    SObjectType sessionType = Schema.getGlobalDescribe()
      .get('MessagingSession');
    if (sessionType == null) {
      return;
    }
    String sessionId =
      sessionType.getDescribe().getKeyPrefix() + '000000000001';
    WL_SaveLead.Request first = WL_TestData.buildSaveRequest(
      'first@example.com'
    );
    first.sessionId = sessionId;
    WL_SaveLead.Request second = WL_TestData.buildSaveRequest(
      'second@example.com'
    );
    second.sessionId = sessionId;
    WL_SaveLead.Result firstResult = WL_TestData.saveLead(first);
    WL_SaveLead.Result secondResult = WL_TestData.saveLead(second);
    Assert.areEqual(
      WL_SaveLead.ALREADY_SAVED,
      secondResult.message,
      'The visitor is told that nothing changed'
    );
    Assert.areEqual(
      firstResult.bookingKey,
      secondResult.bookingKey,
      'A meeting still belongs to the first lead'
    );
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM Lead WHERE Email = 'second@example.com'],
      'No second lead'
    );
  }

  @IsTest
  static void shouldSaveNothing_WhenConsentRecordCannotBeSaved() {
    WL_TestData.configure();
    // Longer than the field on the enquiry, so its insert fails after the lead's.
    String longWording = 'x'.repeat(2500);
    WL_Rules.setting.Consent_Text__c = longWording;
    WL_SaveLead.Request request = WL_TestData.buildSaveRequest(
      'undo@example.com'
    );
    request.consentShown = longWording;
    WL_SaveLead.Result result = WL_TestData.saveLead(request);
    Assert.areEqual(
      'Your details could not be saved. Please try again later.',
      result.errorMessage,
      'No internals are shown'
    );
    Assert.areEqual('', result.bookingKey, 'No key without a save');
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM Lead WHERE Email = 'undo@example.com'],
      'The lead is undone: no lead without a consent record'
    );
  }

  @IsTest
  static void shouldUseAssignmentRule_WhenOwnerIsUnknown() {
    WL_TestData.configure();
    WL_Rules.setting.Lead_Owner__c = 'No_Such_Queue';
    Assert.isTrue(
      WL_TestData.saveLead(WL_TestData.buildSaveRequest('owner@example.com'))
        .isSuccess,
      'A wrong setting must not lose a lead'
    );
  }

  @IsTest
  static void shouldSaveAll_WhenCalledInBulk() {
    WL_TestData.configure();
    List<WL_SaveLead.Request> requests = new List<WL_SaveLead.Request>();
    for (Integer i = 0; i < BULK_SIZE; i++) {
      WL_SaveLead.Request request = WL_TestData.buildSaveRequest(
        'bulk' + i + '@example.com'
      );
      request.fullName =
        'Bulk Test' +
        String.fromCharArray(
          new List<Integer>{ 97 + i / 26, 97 + Math.mod(i, 26) }
        );
      requests.add(request);
    }
    Test.startTest();
    List<WL_SaveLead.Result> results = WL_SaveLead.execute(requests);
    Test.stopTest();
    Set<String> bookingKeys = new Set<String>();
    for (WL_SaveLead.Result result : results) {
      Assert.isTrue(result.isSuccess, result.errorMessage);
      bookingKeys.add(result.bookingKey);
    }
    Assert.areEqual(BULK_SIZE, bookingKeys.size(), 'Every key is different');
    Assert.areEqual(
      BULK_SIZE,
      [SELECT COUNT() FROM Lead WHERE Email LIKE 'bulk%'],
      'Every lead is saved'
    );
  }

  @IsTest
  static void shouldSaveWithoutRecordAccess_WhenUserIsMinimal() {
    User minimalUser = WL_TestData.createMinimalUser();
    System.runAs(minimalUser) {
      WL_TestData.configure();
      WL_SaveLead.Result result = WL_TestData.saveLead(
        WL_TestData.buildSaveRequest('minimal@example.com')
      );
      Assert.isTrue(result.isSuccess, result.errorMessage);
      Assert.isFalse(
        Schema.SObjectType.Lead.isAccessible(),
        'The user cannot read leads'
      );
      Assert.isFalse(
        Schema.SObjectType.WL_Enquiry__c.isAccessible(),
        'The user cannot read enquiries'
      );
    }
    Assert.areEqual(
      1,
      [SELECT COUNT() FROM Lead WHERE Email = 'minimal@example.com'],
      'The lead is saved'
    );
  }
}
