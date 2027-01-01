/** Tests for checking and opening requests in Public_Service_Requests. */
@IsTest
private class PS_RequestTest {
  // ---- Checking ----

  @IsTest
  static void shouldBeReady_WhenEverythingIsGiven() {
    PS_TestData.configure();
    PS_CheckRequest.Result result = PS_TestData.check(
      PS_TestData.buildPothole('12 High Street')
    );
    Assert.areEqual(PS_CheckRequest.READY, result.checkResult, 'Complete');
    Assert.areEqual(
      'Type: Pothole\nWhere: 12 High Street\nWhat is wrong: Deep hole bin/b the road\nSize: about 30 cm\nYour contact details: none given (they are optional)',
      result.summary,
      'Everything that will be saved, and no blank lines'
    );
    Assert.areEqual('', result.missingDetails, 'Nothing is missing');
    Assert.areEqual('', result.duplicateNote, 'No duplicate');
    Assert.areEqual(0, [SELECT COUNT() FROM Case], 'Nothing is saved');
  }

  @IsTest
  static void shouldListOnlyMissingDetails_WhenSomeAreGiven() {
    PS_TestData.configure();
    PS_CheckRequest.Request request = new PS_CheckRequest.Request();
    request.typeName = 'Missed_Bin';
    request.location = '5 Mill Lane';
    request.problem = 'Not emptied';
    request.detail1 = 'not provided';
    PS_CheckRequest.Result result = PS_TestData.check(request);
    Assert.areEqual(PS_CheckRequest.MISSING, result.checkResult, 'Incomplete');
    Assert.areEqual(
      '- Bin type\n- Which day?',
      result.missingDetails,
      'Only what is missing, with the label when there is no question'
    );
    Assert.isFalse(
      PS_TestData.open(result.draft).isSuccess,
      'An incomplete draft cannot be saved'
    );
  }

  @IsTest
  static void shouldAskForLocationAndProblem_WhenOnlyTypeIsGiven() {
    PS_TestData.configure();
    PS_CheckRequest.Request request = new PS_CheckRequest.Request();
    request.typeName = 'Pothole';
    Assert.areEqual(
      '- Where is it?\n- What is wrong?\n- How big is it?',
      PS_TestData.check(request).missingDetails,
      'All required details of the type'
    );
  }

  @IsTest
  static void shouldNotAskForLocation_WhenTypeNeedsNone() {
    PS_TestData.configure();
    PS_CheckRequest.Request request = new PS_CheckRequest.Request();
    request.typeName = 'Website problem';
    request.location = 'somewhere';
    request.problem = 'The bin calendar does not open';
    PS_CheckRequest.Result result = PS_TestData.check(request);
    Assert.areEqual(PS_CheckRequest.READY, result.checkResult, 'Complete');
    Assert.isFalse(result.summary.contains('Where'), result.summary);
  }

  @IsTest
  static void shouldShowSameReportAgain_WhenItWasInterrupted() {
    PS_TestData.configure();
    PS_CheckRequest.Result first = PS_TestData.check(
      PS_TestData.buildPothole('12 High Street')
    );
    PS_CheckRequest.Request resumed = new PS_CheckRequest.Request();
    resumed.earlierDraft = first.draft;
    PS_CheckRequest.Result second = PS_TestData.check(resumed);
    Assert.areEqual(PS_CheckRequest.READY, second.checkResult, 'Complete');
    Assert.areEqual(first.summary, second.summary, 'Nothing changed');
    Assert.areNotEqual(first.draft, second.draft, 'It needs its own yes');
  }

  @IsTest
  static void shouldRefuse_WhenTypeIsUnknown() {
    PS_TestData.configure();
    PS_CheckRequest.Request request = PS_TestData.buildPothole('High Street');
    for (String typeName : new List<String>{ 'Noise', '', null }) {
      request.typeName = typeName;
      PS_CheckRequest.Result result = PS_TestData.check(request);
      Assert.areEqual(
        PS_CheckRequest.REFUSED,
        result.checkResult,
        'Type: ' + typeName
      );
      Assert.areEqual(
        'Please choose one of these: Pothole, Missed bin, Website problem.',
        result.errorMessage,
        'Says what can be chosen'
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenPersonIsMentioned() {
    PS_TestData.configure();
    PS_CheckRequest.Request flagged = PS_TestData.buildPothole('High Street');
    flagged.mentionsPerson = true;
    PS_CheckRequest.Request named = PS_TestData.buildPothole('High Street');
    named.problem = 'I saw Mr Example dig this hole';
    for (
      PS_CheckRequest.Request request : new List<PS_CheckRequest.Request>{
        flagged,
        named
      }
    ) {
      PS_CheckRequest.Result result = PS_TestData.check(request);
      Assert.areEqual(PS_CheckRequest.REFUSED, result.checkResult, 'Refused');
      Assert.isTrue(
        result.errorMessage.startsWith('This chat cannot take reports that'),
        result.errorMessage
      );
      Assert.areEqual('', result.draft, 'Nothing can be saved');
    }
  }

  @IsTest
  static void shouldRefuse_WhenTextHasLinkOrIsTooLong() {
    PS_TestData.configure();
    PS_CheckRequest.Request withLink = PS_TestData.buildPothole(
      'see www.example.com'
    );
    PS_CheckRequest.Request tooLong = PS_TestData.buildPothole('x'.repeat(201));
    Assert.areEqual(
      'Links cannot be accepted. Please describe it in words.',
      PS_TestData.check(withLink).errorMessage,
      'No links'
    );
    Assert.areEqual(
      'The text for "Where" is too long. Please use up to 200 characters.',
      PS_TestData.check(tooLong).errorMessage,
      'Refused, not cut off'
    );
  }

  @IsTest
  static void shouldRefuse_WhenContactDetailsLookWrong() {
    PS_TestData.configure();
    PS_CheckRequest.Request badName = PS_TestData.buildPothole('High Street');
    badName.reporterName = '12345';
    PS_CheckRequest.Request badEmail = PS_TestData.buildPothole('High Street');
    badEmail.reporterEmail = 'not-an-email';
    PS_CheckRequest.Request badPhone = PS_TestData.buildPothole('High Street');
    badPhone.reporterPhone = 'call me';
    Map<PS_CheckRequest.Request, String> expected = new Map<PS_CheckRequest.Request, String>{
      badName => 'That name',
      badEmail => 'That does not look like a valid email',
      badPhone => 'That does not look like a valid phone'
    };
    for (PS_CheckRequest.Request request : expected.keySet()) {
      PS_CheckRequest.Result result = PS_TestData.check(request);
      Assert.isTrue(
        result.errorMessage.startsWith(expected.get(request)),
        result.errorMessage
      );
    }
  }

  @IsTest
  static void shouldMentionOpenDuplicate_WhenPlaceIsWrittenDifferently() {
    PS_TestData.configure();
    PS_TestData.openPothole('12 High Street');
    PS_CheckRequest.Result result = PS_TestData.check(
      PS_TestData.buildPothole('outside 12, high St.')
    );
    Assert.areEqual(
      PS_CheckRequest.DUPLICATE_NOTE,
      result.duplicateNote,
      'Says only that there is one'
    );
    Assert.areEqual(PS_CheckRequest.READY, result.checkResult, 'Can be sent');
  }

  @IsTest
  static void shouldNotMentionDuplicate_WhenItIsClosedOrElsewhere() {
    PS_TestData.configure();
    PS_TestData.openPothole('12 High Street');
    Assert.areEqual(
      '',
      PS_TestData.check(PS_TestData.buildPothole('14 High Street'))
        .duplicateNote,
      'Another place'
    );
    Case reported = [SELECT Id FROM Case];
    reported.Status = [
      SELECT ApiName
      FROM CaseStatus
      WHERE IsClosed = TRUE
      LIMIT 1
    ]
    .ApiName;
    update reported;
    Assert.areEqual(
      '',
      PS_TestData.check(PS_TestData.buildPothole('12 High Street'))
        .duplicateNote,
      'No longer open'
    );
  }

  @IsTest
  static void shouldNotMentionDuplicate_WhenTypeKeepsItPrivate() {
    PS_TestData.configure();
    PS_RequestTypes.activeTypes[0].Mention_Duplicates__c = false;
    PS_TestData.openPothole('12 High Street');
    Assert.areEqual(
      '',
      PS_TestData.check(PS_TestData.buildPothole('12 High Street'))
        .duplicateNote,
      'Nobody learns that a household reported something'
    );
  }

  @IsTest
  static void shouldCheckAll_WhenCalledInBulk() {
    PS_TestData.configure();
    PS_TestData.openPothole('0 High Street');
    List<PS_CheckRequest.Request> requests = new List<PS_CheckRequest.Request>();
    for (Integer i = 0; i < PS_TestData.BULK_SIZE; i++) {
      requests.add(PS_TestData.buildPothole(i + ' High Street'));
    }
    Test.startTest();
    List<PS_CheckRequest.Result> results = PS_CheckRequest.execute(requests);
    Test.stopTest();
    Assert.areEqual(PS_TestData.BULK_SIZE, results.size(), 'One per input');
    Assert.areNotEqual('', results[0].duplicateNote, 'The first is known');
    Assert.areEqual('', results[250].duplicateNote, 'The last is not');
  }

  // ---- Saving ----

  @IsTest
  static void shouldOpenCase_WhenDraftIsComplete() {
    PS_TestData.configure();
    PS_CheckRequest.Request request = PS_TestData.buildPothole(
      '12 High Street'
    );
    request.reporterName = 'Test Resident';
    request.reporterEmail = 'Resident@Example.com';
    request.reporterPhone = '+44 1632 960000';
    Test.startTest();
    PS_OpenRequest.Result result = PS_TestData.open(
      PS_TestData.check(request).draft
    );
    Test.stopTest();
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Case saved = [
      SELECT
        CaseNumber,
        Subject,
        Description,
        Origin,
        OwnerId,
        SuppliedName,
        SuppliedEmail,
        SuppliedPhone,
        ContactId,
        PS_Request_Type__c,
        PS_Location__c,
        PS_Duplicate_Of__c
      FROM Case
    ];
    Assert.areEqual('Pothole: 12 High Street', saved.Subject, 'Subject');
    Assert.isTrue(
      saved.Description.startsWith('Type: Pothole\nWhere: 12 High Street'),
      saved.Description
    );
    Assert.isFalse(
      saved.Description.contains('960000'),
      'Contact details are only in their own fields'
    );
    Assert.areEqual('Web', saved.Origin, 'Origin');
    Assert.areEqual(UserInfo.getUserId(), saved.OwnerId, 'Configured owner');
    Assert.areEqual('Test Resident', saved.SuppliedName, 'Name');
    Assert.areEqual('resident@example.com', saved.SuppliedEmail, 'Email');
    Assert.areEqual('+44 1632 960000', saved.SuppliedPhone, 'Phone');
    Assert.isNull(saved.ContactId, 'Not linked to a contact: not verified');
    Assert.areEqual('Pothole', saved.PS_Request_Type__c, 'Type');
    Assert.areEqual('12 High Street', saved.PS_Location__c, 'Location');
    Assert.isNull(saved.PS_Duplicate_Of__c, 'No duplicate');
    Assert.areEqual(
      saved.CaseNumber,
      PS_TestData.readLine(result.message, 'Reference'),
      'The reference is the case number'
    );
    Assert.isTrue(
      result.message.endsWith(
        'Target: we aim to respond within 10 working days. This is a target, not a promise.'
      ),
      result.message
    );
  }

  @IsTest
  static void shouldStoreOnlyHash_WhenCaseIsOpened() {
    PS_TestData.configure();
    String code = PS_TestData.readLine(
      PS_TestData.openPothole('High Street'),
      'Tracking code'
    );
    Assert.isTrue(
      Pattern.matches('([0-9A-HJKMNP-TV-Z]{4}-){3}[0-9A-HJKMNP-TV-Z]{4}', code),
      'Four groups of four: ' + code.length()
    );
    String storedHash = [SELECT PS_Tracking_Hash__c FROM Case]
    .PS_Tracking_Hash__c;
    Assert.areEqual(97, storedHash.length(), 'Salt, separator and SHA-256');
    Assert.isFalse(
      storedHash.containsIgnoreCase(code.remove('-')),
      'The code is not stored'
    );
  }

  @IsTest
  static void shouldLinkDuplicateForStaff_WhenOneIsOpen() {
    PS_TestData.configure();
    PS_TestData.openPothole('12 High Street');
    Id firstId = [SELECT Id FROM Case].Id;
    String message = PS_TestData.openPothole('12 High St');
    Case second = [SELECT PS_Duplicate_Of__c FROM Case WHERE Id != :firstId];
    Assert.areEqual(firstId, second.PS_Duplicate_Of__c, 'Staff see the link');
    Assert.isFalse(message.containsIgnoreCase('duplicate'), message);
  }

  @IsTest
  static void shouldSaveOnce_WhenSameDraftIsSentAgain() {
    PS_TestData.configure();
    String draft = PS_TestData.check(PS_TestData.buildPothole('High Street'))
      .draft;
    PS_TestData.open(draft);
    PS_OpenRequest.Result repeated = PS_TestData.open(draft);
    Assert.areEqual(
      PS_OpenRequest.ALREADY_SAVED,
      repeated.message,
      'Says that it was saved before'
    );
    Assert.areEqual(1, [SELECT COUNT() FROM Case], 'One yes, one case');
  }

  @IsTest
  static void shouldRefuseToSave_WhenDraftIsNotComplete() {
    PS_TestData.configure();
    String draft = PS_TestData.check(PS_TestData.buildPothole('High Street'))
      .draft;
    List<String> badDrafts = new List<String>{
      null,
      'not a draft',
      '{}',
      draft.replace('about 30 cm', ''),
      draft.replace('about 30 cm', 'dug by Mr Example')
    };
    for (String badDraft : badDrafts) {
      PS_OpenRequest.Result result = PS_TestData.open(badDraft);
      Assert.isFalse(result.isSuccess, 'Refused: ' + badDraft);
      Assert.areNotEqual('', result.errorMessage, 'Says why: ' + badDraft);
    }
    Assert.areEqual(0, [SELECT COUNT() FROM Case], 'Nothing was saved');
  }

  @IsTest
  static void shouldRefuseToSave_WhenTypeWasSwitchedOff() {
    PS_TestData.configure();
    String draft = PS_TestData.check(PS_TestData.buildPothole('High Street'))
      .draft;
    PS_RequestTypes.activeTypes.remove(0);
    Assert.isFalse(PS_TestData.open(draft).isSuccess, 'Checked again');
  }

  @IsTest
  static void shouldRefuseToSave_WhenDailyLimitIsReached() {
    PS_TestData.configure();
    PS_Rules.setting.Max_Requests_Per_Day__c = 1;
    PS_TestData.openPothole('1 High Street');
    PS_OpenRequest.Result refused = PS_TestData.open(
      PS_TestData.check(PS_TestData.buildPothole('2 High Street')).draft
    );
    Assert.areEqual(PS_OpenRequest.CLOSED, refused.errorMessage, 'Closed');
    Assert.areEqual(1, [SELECT COUNT() FROM Case], 'Only the first');
  }

  @IsTest
  static void shouldRefuseToSave_WhenConversationLimitIsReached() {
    PS_TestData.configure();
    List<PS_OpenRequest.Request> requests = new List<PS_OpenRequest.Request>();
    for (Integer i = 0; i < 4; i++) {
      PS_OpenRequest.Request request = new PS_OpenRequest.Request();
      request.draft = PS_TestData.check(PS_TestData.buildPothole(i + ' A St'))
        .draft;
      request.sessionId = PS_TestData.buildSessionId();
      requests.add(request);
    }
    List<PS_OpenRequest.Result> results = PS_OpenRequest.execute(requests);
    Assert.isTrue(results[2].isSuccess, results[2].errorMessage);
    Assert.areEqual(
      PS_OpenRequest.CLOSED,
      results[3].errorMessage,
      'The fourth is refused'
    );
    PS_GetRequestTypes.Request next = new PS_GetRequestTypes.Request();
    next.sessionId = PS_TestData.buildSessionId();
    Assert.isFalse(
      PS_GetRequestTypes.execute(
          new List<PS_GetRequestTypes.Request>{ next }
        )[0]
        .reportsOpen,
      'The agent does not start another report'
    );
  }

  @IsTest
  static void shouldSaveNothing_WhenSalesforceRefusesTheCase() {
    PS_TestData.configure();
    String draft = PS_TestData.check(PS_TestData.buildPothole('High Street'))
      .draft;
    // Too long for the field, so the insert fails as it would on a blocking rule.
    PS_Rules.setting.Case_Origin__c = 'x'.repeat(300);
    PS_OpenRequest.Result result = PS_TestData.open(draft);
    Assert.isFalse(result.isSuccess, 'Not saved');
    Assert.areEqual('', result.message, 'No reference is given');
    Assert.areEqual(
      PS_OpenRequest.FAILED,
      result.errorMessage,
      'No system details'
    );
  }

  @IsTest
  static void shouldStillSave_WhenOwnerIsBlankOrUnknown() {
    PS_TestData.configure();
    PS_Rules.setting.Case_Owner__c = null;
    Assert.areNotEqual('', PS_TestData.openPothole('1 High St'), 'Blank');
    PS_Rules.setting.Case_Owner__c = 'No_Such_Queue';
    Assert.areNotEqual('', PS_TestData.openPothole('2 High St'), 'Unknown');
  }

  @IsTest
  static void shouldSaveAll_WhenCalledInBulk() {
    PS_TestData.configure();
    List<PS_CheckRequest.Request> reports = new List<PS_CheckRequest.Request>();
    for (Integer i = 0; i < PS_TestData.BULK_SIZE; i++) {
      reports.add(PS_TestData.buildPothole(i + ' High Street'));
    }
    List<PS_OpenRequest.Request> requests = new List<PS_OpenRequest.Request>();
    for (PS_CheckRequest.Result checked : PS_CheckRequest.execute(reports)) {
      PS_OpenRequest.Request request = new PS_OpenRequest.Request();
      request.draft = checked.draft;
      requests.add(request);
    }
    Test.startTest();
    List<PS_OpenRequest.Result> results = PS_OpenRequest.execute(requests);
    Test.stopTest();
    Set<String> codes = new Set<String>();
    for (PS_OpenRequest.Result result : results) {
      codes.add(PS_TestData.readLine(result.message, 'Tracking code'));
    }
    Assert.areEqual(PS_TestData.BULK_SIZE, codes.size(), 'All codes differ');
    Assert.areEqual(
      PS_TestData.BULK_SIZE,
      [SELECT COUNT() FROM Case],
      'One case each'
    );
  }
}
