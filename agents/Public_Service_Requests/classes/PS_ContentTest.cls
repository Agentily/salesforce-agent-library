/** Tests for danger screening, answers, types and access in Public_Service_Requests. */
@IsTest
private class PS_ContentTest {
  private static PS_ScreenMessage.Result screen(String messageText) {
    PS_ScreenMessage.Request request = new PS_ScreenMessage.Request();
    request.messageText = messageText;
    return PS_ScreenMessage.execute(
      new List<PS_ScreenMessage.Request>{ request }
    )[0];
  }

  private static List<PS_GetRequestTypes.Result> getTypes(Integer howMany) {
    List<PS_GetRequestTypes.Request> requests = new List<PS_GetRequestTypes.Request>();
    for (Integer i = 0; i < howMany; i++) {
      requests.add(new PS_GetRequestTypes.Request());
    }
    return PS_GetRequestTypes.execute(requests);
  }

  private static PS_GetAnswers.Result getAnswers(String maxAnswers) {
    PS_GetAnswers.Request request = new PS_GetAnswers.Request();
    request.maxAnswers = maxAnswers;
    return PS_GetAnswers.execute(new List<PS_GetAnswers.Request>{ request })[0];
  }

  // ---- Danger ----

  @IsTest
  static void shouldFindDanger_WhenAllTermsOfLineAreThere() {
    PS_TestData.configure();
    for (
      String messageText : new List<String>{
        'I can SMELL gas!',
        'Strong gas-like smells near the pothole',
        'A bin is on\nfire'
      }
    ) {
      PS_ScreenMessage.Result result = screen(messageText);
      Assert.isTrue(result.dangerFound, messageText);
      Assert.areEqual(
        'Contact your local emergency services now.',
        result.emergencyText,
        'The approved wording'
      );
    }
  }

  @IsTest
  static void shouldNotFindDanger_WhenTermsAreMissing() {
    PS_TestData.configure();
    for (
      String messageText : new List<String>{
        'The bins smell',
        'Near the fire station',
        'The lesson first',
        '',
        null
      }
    ) {
      Assert.isFalse(screen(messageText).dangerFound, 'Text: ' + messageText);
    }
  }

  @IsTest
  static void shouldGiveDefaultAdvice_WhenSettingsAreBlank() {
    PS_Rules.setting = new PS_Setting__mdt();
    PS_ScreenMessage.Result result = screen('A house is on fire');
    Assert.isFalse(result.dangerFound, 'No words are set');
    Assert.areEqual(
      PS_ScreenMessage.DEFAULT_ADVICE,
      result.emergencyText,
      'There is always some advice'
    );
  }

  @IsTest
  static void shouldScreenAll_WhenCalledInBulk() {
    PS_TestData.configure();
    List<PS_ScreenMessage.Request> requests = new List<PS_ScreenMessage.Request>();
    for (Integer i = 0; i < PS_TestData.BULK_SIZE; i++) {
      PS_ScreenMessage.Request request = new PS_ScreenMessage.Request();
      request.messageText = i == 250 ? 'It is on fire' : 'Pothole ' + i;
      requests.add(request);
    }
    List<PS_ScreenMessage.Result> results = PS_ScreenMessage.execute(requests);
    Assert.isFalse(results[249].dangerFound, 'A plain report');
    Assert.isTrue(results[250].dangerFound, 'The last message');
  }

  // ---- Types ----

  @IsTest
  static void shouldDescribeTypes_WhenReportsAreOpen() {
    PS_TestData.configure();
    List<PS_GetRequestTypes.Result> results = getTypes(PS_TestData.BULK_SIZE);
    Assert.areEqual(PS_TestData.BULK_SIZE, results.size(), 'One per input');
    Assert.isTrue(results[250].reportsOpen, 'Open');
    Assert.areEqual(
      '- Pothole\n  Covers: Holes in a road\n  location: Where is it?\n  detail1: How big is it?\n  Target: we aim to respond within 10 working days. This is a target, not a promise.\n' +
        '- Missed bin\n  location: Which address?\n  detail1: Bin type\n  detail2: Which day?\n  Sample target: we aim to respond within 1 working day. This is a target, not a promise.\n' +
        '- Website problem\n  There is no target time for this type of request.',
      results[0].requestTypes,
      'Everything the agent needs'
    );
  }

  @IsTest
  static void shouldCloseReports_WhenLimitIsBlankOrNoTypes() {
    PS_TestData.configure();
    PS_Rules.setting.Max_Requests_Per_Day__c = null;
    Assert.isFalse(getTypes(1)[0].reportsOpen, 'A blank limit means none');
    PS_TestData.configure();
    PS_RequestTypes.activeTypes = new List<PS_Request_Type__mdt>();
    PS_GetRequestTypes.Result result = getTypes(1)[0];
    Assert.isFalse(result.reportsOpen, 'Nothing can be reported');
    Assert.areEqual(
      'No request types are set up yet.',
      result.errorMessage,
      'Says why'
    );
  }

  @IsTest
  static void shouldReadDeployedRecords_WhenNothingIsStubbed() {
    Assert.isNotNull(getTypes(1)[0].requestTypes, 'Types can be read');
    Assert.isNotNull(getAnswers('60').answers, 'Answers can be read');
    Assert.isNotNull(screen('Hello').emergencyText, 'Settings can be read');
  }

  // ---- Answers ----

  @IsTest
  static void shouldLabelSamplesAndSkipIncomplete_WhenAnswersAreRead() {
    PS_GetAnswers.approvedAnswers = new List<PS_Answer__mdt>{
      new PS_Answer__mdt(
        Question__c = 'Opening hours?',
        Answer__c = 'Nine to five.',
        Is_Sample__c = true
      ),
      new PS_Answer__mdt(Question__c = 'No answer yet'),
      new PS_Answer__mdt(Question__c = 'Photos?', Answer__c = 'Not here.')
    };
    Assert.areEqual(
      '- Opening hours?\n  [SAMPLE] Nine to five.\n- Photos?\n  Not here.',
      getAnswers('none').answers,
      'Complete answers only'
    );
    Assert.areEqual(
      '- Opening hours?\n  [SAMPLE] Nine to five.',
      getAnswers('1').answers,
      'The limit is respected'
    );
  }

  @IsTest
  static void shouldFail_WhenThereAreNoAnswers() {
    PS_GetAnswers.approvedAnswers = new List<PS_Answer__mdt>();
    PS_GetAnswers.Result result = getAnswers('60');
    Assert.isFalse(result.isSuccess, 'No answers');
    Assert.areEqual(
      'There are no approved answers yet.',
      result.errorMessage,
      'Says why'
    );
  }

  // ---- Access ----

  @IsTest
  static void shouldWorkWithoutObjectAccess_WhenUserHasOnlyAgentPermissions() {
    User agentUser = PS_TestData.createAgentUser();
    System.runAs(agentUser) {
      PS_TestData.configure();
      PS_Rules.setting.Case_Owner__c = null;
      String message = PS_TestData.openPothole('12 High Street');
      String reference = PS_TestData.readLine(message, 'Reference');
      Assert.isFalse(
        PS_TestData.lookUp(reference, PS_TestData.WRONG_CODE).isSuccess,
        'A wrong code is counted and refused'
      );
      Assert.isTrue(
        PS_TestData.lookUp(
            reference,
            PS_TestData.readLine(message, 'Tracking code')
          )
          .isSuccess,
        'The right code works'
      );
      Assert.isFalse(
        Schema.SObjectType.Case.isAccessible(),
        'The user cannot read cases'
      );
      Assert.isFalse(
        Schema.SObjectType.PS_Guard__c.isAccessible(),
        'Or the counters'
      );
    }
  }

  @IsTest
  static void shouldHideKeys_WhenUserHasStaffPermissions() {
    Set<String> visibleFields = new Set<String>();
    for (FieldPermissions permission : [
      SELECT Field
      FROM FieldPermissions
      WHERE Parent.Name = 'Public_Service_Requests_Staff'
    ]) {
      visibleFields.add(permission.Field);
    }
    Assert.isTrue(
      visibleFields.contains('Case.PS_Public_Update__c'),
      'Staff can write the public update'
    );
    Assert.isFalse(
      visibleFields.contains('Case.PS_Tracking_Hash__c'),
      'The hash stays hidden'
    );
  }
}
