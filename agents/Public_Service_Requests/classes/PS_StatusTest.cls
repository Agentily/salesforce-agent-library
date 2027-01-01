/** Tests for the status lookup of Public_Service_Requests. */
@IsTest
private class PS_StatusTest {
  private static String reference;
  private static String code;

  private static void openOne() {
    PS_TestData.configure();
    String message = PS_TestData.openPothole('12 High Street');
    reference = PS_TestData.readLine(message, 'Reference');
    code = PS_TestData.readLine(message, 'Tracking code');
  }

  private static String today() {
    return Datetime.now().format('d MMMM yyyy');
  }

  @IsTest
  static void shouldShowStatus_WhenReferenceAndCodeMatch() {
    openOne();
    Test.startTest();
    PS_GetStatus.Result result = PS_TestData.lookUp(reference, code);
    Test.stopTest();
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Assert.areEqual(
      'Type: Pothole\nStatus: Received\nReported: ' +
        today() +
        '\nUpdate from the team: none yet',
      result.statusText,
      'Exactly what may be shown'
    );
  }

  @IsTest
  static void shouldAcceptCode_WhenTypedLoosely() {
    openOne();
    PS_GetStatus.Result result = PS_TestData.lookUp(
      '#' + Integer.valueOf(reference),
      ' ' +
      code.toLowerCase().replace('-', ' ').replace('0', 'o').replace('1', 'l')
    );
    Assert.isTrue(result.isSuccess, 'Case, spaces and look-alikes are fine');
  }

  @IsTest
  static void shouldHideEverythingInternal_WhenStaffWorkedOnIt() {
    openOne();
    Case worked = [SELECT Id FROM Case];
    worked.Status = 'Working';
    worked.Description = 'Secret internal note';
    worked.SuppliedName = 'Secret Resident';
    worked.PS_Public_Update__c = 'We will\ninspect it <b>soon</b>.';
    update worked;
    PS_GetStatus.Result result = PS_TestData.lookUp(reference, code);
    Assert.areEqual(
      'Type: Pothole\nStatus: In progress\nReported: ' +
        today() +
        '\nUpdate from the team: "We will inspect it bsoon/b."',
      result.statusText,
      'Only the public update, without markup'
    );
  }

  @IsTest
  static void shouldShowClosedDate_WhenClosed() {
    openOne();
    Case done = [SELECT Id FROM Case];
    done.Status = [SELECT ApiName FROM CaseStatus WHERE IsClosed = TRUE LIMIT 1]
    .ApiName;
    update done;
    String statusText = PS_TestData.lookUp(reference, code).statusText;
    Assert.isTrue(
      statusText.contains('Status: Closed\nReported: ' + today()) &&
      statusText.contains('Closed: ' + today()),
      statusText
    );
  }

  @IsTest
  static void shouldReplyTheSame_WhenReferenceOrCodeIsWrong() {
    openOne();
    Case other = new Case(Subject = 'Not from this agent');
    insert other;
    String otherReference = [SELECT CaseNumber FROM Case WHERE Id = :other.Id]
    .CaseNumber;
    List<PS_GetStatus.Result> refusals = new List<PS_GetStatus.Result>{
      PS_TestData.lookUp(reference, PS_TestData.WRONG_CODE),
      PS_TestData.lookUp('99999999', code),
      PS_TestData.lookUp(otherReference, code),
      PS_TestData.lookUp('%', '%'),
      PS_TestData.lookUp(null, null)
    };
    for (PS_GetStatus.Result refusal : refusals) {
      Assert.isFalse(refusal.isSuccess, 'Refused');
      Assert.areEqual('', refusal.statusText, 'Nothing is shown');
      Assert.areEqual('not_found', refusal.lookupResult, 'Same result');
      Assert.areEqual(
        PS_GetStatus.NOT_FOUND,
        refusal.errorMessage,
        'Same words for each'
      );
    }
  }

  @IsTest
  static void shouldRefuseCode_WhenItBelongsToAnotherRequest() {
    openOne();
    String secondReference = PS_TestData.readLine(
      PS_TestData.openPothole('99 Low Road'),
      'Reference'
    );
    Assert.isFalse(
      PS_TestData.lookUp(secondReference, code).isSuccess,
      'A code opens only its own request'
    );
  }

  @IsTest
  static void shouldPauseWithSameReply_WhenCodeIsWrongTooOften() {
    openOne();
    for (Integer i = 0; i < 3; i++) {
      PS_TestData.lookUp(reference, PS_TestData.WRONG_CODE);
    }
    PS_GetStatus.Result paused = PS_TestData.lookUp(reference, code);
    Assert.isFalse(paused.isSuccess, 'Even the right code is refused');
    Assert.areEqual(
      PS_GetStatus.NOT_FOUND,
      paused.errorMessage,
      'The pause does not show that the reference exists'
    );
    PS_Rules.fixedNow = Datetime.now().addMinutes(31);
    Assert.isTrue(
      PS_TestData.lookUp(reference, code).isSuccess,
      'Works again after the pause'
    );
  }

  @IsTest
  static void shouldStartCountingAgain_WhenCodeIsRight() {
    openOne();
    PS_TestData.lookUp(reference, PS_TestData.WRONG_CODE);
    PS_TestData.lookUp(reference, PS_TestData.WRONG_CODE);
    PS_TestData.lookUp(reference, code);
    PS_TestData.lookUp(reference, PS_TestData.WRONG_CODE);
    PS_TestData.lookUp(reference, PS_TestData.WRONG_CODE);
    Assert.isTrue(
      PS_TestData.lookUp(reference, code).isSuccess,
      'Not paused, because the right code reset the count'
    );
  }

  @IsTest
  static void shouldPauseSession_WhenManyReferencesAreTried() {
    openOne();
    List<PS_GetStatus.Request> requests = new List<PS_GetStatus.Request>();
    for (
      String tried : new List<String>{ '90000001', '90000002', '90000003' }
    ) {
      PS_GetStatus.Request guess = new PS_GetStatus.Request();
      guess.reference = tried;
      guess.trackingCode = PS_TestData.WRONG_CODE;
      guess.sessionId = PS_TestData.buildSessionId();
      requests.add(guess);
    }
    PS_GetStatus.Request correct = new PS_GetStatus.Request();
    correct.reference = reference;
    correct.trackingCode = code;
    correct.sessionId = PS_TestData.buildSessionId();
    requests.add(correct);
    Assert.isFalse(
      PS_GetStatus.execute(requests)[3].isSuccess,
      'The session is paused'
    );
    Assert.isTrue(
      PS_TestData.lookUp(reference, code).isSuccess,
      'Other conversations are not'
    );
  }

  @IsTest
  static void shouldNotQueryCases_WhenNoReferenceIsValid() {
    PS_TestData.configure();
    Integer queriesBefore = Limits.getQueries();
    PS_TestData.lookUp('no such thing!', 'x');
    Assert.areEqual(queriesBefore, Limits.getQueries(), 'No query was run');
  }

  @IsTest
  static void shouldAnswerAll_WhenCalledInBulk() {
    openOne();
    PS_Rules.setting.Max_Failed_Checks__c = 1000;
    List<PS_GetStatus.Request> requests = new List<PS_GetStatus.Request>();
    for (Integer i = 0; i < PS_TestData.BULK_SIZE; i++) {
      PS_GetStatus.Request request = new PS_GetStatus.Request();
      request.reference = reference;
      request.trackingCode = i == 250 ? code : PS_TestData.WRONG_CODE;
      requests.add(request);
    }
    Test.startTest();
    List<PS_GetStatus.Result> results = PS_GetStatus.execute(requests);
    Test.stopTest();
    Assert.isFalse(results[0].isSuccess, 'Wrong code');
    Assert.isTrue(results[250].isSuccess, 'Right code');
  }
}
