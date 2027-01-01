/** Tests the candidate updates and how they are saved. */
@IsTest
private class RC_DraftTest {
  @TestSetup
  static void setUp() {
    RC_TestData.createAll();
  }

  private static RC_PrepareDraft.Result prepare(String kind) {
    RC_PrepareDraft.Request request = new RC_PrepareDraft.Request();
    request.application = RC_TestData.CANDIDATE;
    request.kind = kind;
    return RC_PrepareDraft.execute(
      new List<RC_PrepareDraft.Request>{ request }
    )[0];
  }

  private static RC_PrepareDraft.Result prepareAsRecruiter(String kind) {
    RC_TestData.useFixedSettings();
    RC_PrepareDraft.Result result;
    System.runAs(RC_TestData.getRecruiter()) {
      result = prepare(kind);
    }
    return result;
  }

  private static RC_SaveDraft.Request confirm(RC_PrepareDraft.Result shown) {
    RC_SaveDraft.Request request = new RC_SaveDraft.Request();
    request.application = shown.applicationId;
    request.kind = shown.checkedKind;
    request.confirmedProposal = shown.proposal;
    return request;
  }

  private static RC_SaveDraft.Result save(RC_SaveDraft.Request request) {
    return RC_SaveDraft.execute(new List<RC_SaveDraft.Request>{ request })[0];
  }

  private static void assertRefused(String kind, String expected) {
    RC_PrepareDraft.Result result = prepareAsRecruiter(kind);
    Assert.isFalse(result.isSuccess, 'Must be refused: ' + expected);
    Assert.isTrue(
      result.errorMessage.contains(expected),
      'Expected "' + expected + '" but got: ' + result.errorMessage
    );
  }

  @IsTest
  static void shouldWriteReceived_WhenApplicationIsOpen() {
    RC_PrepareDraft.Result result = prepareAsRecruiter('received');
    Assert.isTrue(
      result.proposal.endsWith(
        'Subject: Your application for Example Engineer\n\nDear Sample Candidate One,\n\nThank you for your application. We received it on Mon 6 Jan 2031. We will contact you when there is news.\n\nKind regards,\nExample Hiring Team'
      ),
      'Draft: ' + result.proposal + result.errorMessage
    );
  }

  @IsTest
  static void shouldPromiseNoDate_WhenDelayed() {
    RC_PrepareDraft.Result result = prepareAsRecruiter('delay');
    Assert.isTrue(
      result.proposal.contains('There is no decision to share yet.'),
      'Draft: ' + result.proposal + result.errorMessage
    );
    Assert.isFalse(result.proposal.contains('2031'), 'No date is promised');
  }

  @IsTest
  static void shouldGiveInterviewDetails_WhenScheduled() {
    RC_TestData.useFixedSettings();
    RC_TestData.createInterview(RC_TestData.getInterviewer().Id, 1, 10);
    RC_PrepareDraft.Result result = prepareAsRecruiter('interview');
    Assert.isTrue(
      result.proposal.contains(
        'Tue 7 Jan 2031, 10:00 to 10:45 (Europe/Paris time)\nFormat: Video\nInterviewer: '
      ),
      'Draft: ' + result.proposal + result.errorMessage
    );
  }

  @IsTest
  static void shouldRefuseInterviewDetails_WhenEventIsGone() {
    RC_TestData.useFixedSettings();
    RC_Interview__c interview = RC_TestData.createInterview(
      RC_TestData.getInterviewer().Id,
      1,
      10
    );
    update new RC_Interview__c(Id = interview.Id, Event_Id__c = interview.Id);
    assertRefused('interview', 'was changed or deleted by hand');
  }

  @IsTest
  static void shouldRefuseInterviewDetails_WhenNothingIsScheduled() {
    assertRefused('interview', 'has no coming interview to write about');
  }

  @IsTest
  static void shouldRefuseDecision_WhenNobodyRecordedOne() {
    assertRefused(
      'decision',
      'A person must record it on the application first.'
    );
  }

  @IsTest
  static void shouldWriteRejectionWithoutReason_WhenRecorded() {
    RC_TestData.changeApplication(
      new RC_Application__c(
        Decision__c = 'Not Progressing',
        Coordination_Notes__c = 'Secret opinion'
      )
    );
    RC_PrepareDraft.Result result = prepareAsRecruiter('decision');
    Assert.isTrue(
      result.proposal.contains(
        'we will not be taking your application further'
      ),
      'Draft: ' + result.proposal + result.errorMessage
    );
    Assert.isFalse(
      result.proposal.contains('Secret opinion'),
      'Notes never go in a message'
    );
  }

  @IsTest
  static void shouldWriteOffer_WhenRecorded() {
    RC_TestData.changeApplication(
      new RC_Application__c(Decision__c = 'Offer', Stage__c = 'Offer')
    );
    Assert.isTrue(
      prepareAsRecruiter('decision')
        .proposal.contains('This message is not a contract.'),
      'The offer has no terms'
    );
  }

  @IsTest
  static void shouldRefuseDecision_WhenStageDisagrees() {
    RC_TestData.changeApplication(
      new RC_Application__c(Decision__c = 'Offer', Stage__c = 'Rejected')
    );
    assertRefused(
      'decision',
      'A person must check and correct the record first.'
    );
  }

  @IsTest
  static void shouldRefuseDelay_WhenDecisionIsNo() {
    RC_TestData.changeApplication(
      new RC_Application__c(Decision__c = 'Not Progressing')
    );
    assertRefused('delay', 'would mislead the candidate');
  }

  @IsTest
  static void shouldRefuseAnyUpdate_WhenWithdrawn() {
    RC_TestData.changeApplication(
      new RC_Application__c(Stage__c = 'Withdrawn')
    );
    assertRefused('received', 'was withdrawn');
  }

  @IsTest
  static void shouldAskForKind_WhenUnknown() {
    assertRefused('praise', 'Which update?');
  }

  @IsTest
  static void shouldSaveExactDraftAsTask_WhenConfirmed() {
    RC_TestData.useFixedSettings();
    User recruiter = RC_TestData.getRecruiter();
    System.runAs(recruiter) {
      RC_PrepareDraft.Result shown = prepare('received');
      Test.startTest();
      RC_SaveDraft.Result saved = save(confirm(shown));
      Test.stopTest();
      Assert.isTrue(saved.isSuccess, 'Error: ' + saved.errorMessage);
      Task draft = [
        SELECT Description, OwnerId, WhatId, Status
        FROM Task
        WHERE Id = :saved.taskId
        LIMIT 1
      ];
      Assert.isTrue(draft.Description.startsWith('DRAFT, NOT SENT.'), 'Marked');
      Assert.isTrue(
        shown.proposal.endsWith(draft.Description.substringAfter('\n\n')),
        'The saved text is the text that was shown'
      );
      Assert.areEqual(recruiter.Id, draft.OwnerId, 'Assigned to the recruiter');
      Assert.areEqual(shown.applicationId, draft.WhatId, 'On the application');
    }
  }

  @IsTest
  static void shouldSaveOnce_WhenSameYesIsUsedTwice() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      RC_SaveDraft.Request request = confirm(prepare('received'));
      Test.startTest();
      save(request);
      RC_SaveDraft.Result second = save(request);
      Test.stopTest();
      Assert.isTrue(
        second.errorMessage.contains('already has a draft of this kind'),
        'Error: ' + second.errorMessage
      );
      Assert.areEqual(1, [SELECT COUNT() FROM Task], 'One task');
    }
  }

  @IsTest
  static void shouldSaveOnce_WhenSameDraftIsInOneBatch() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      RC_SaveDraft.Request request = confirm(prepare('received'));
      List<RC_SaveDraft.Request> requests = new List<RC_SaveDraft.Request>();
      for (Integer i = 0; i < RC_TestData.BULK_SIZE; i++) {
        requests.add(request);
      }
      Test.startTest();
      List<RC_SaveDraft.Result> results = RC_SaveDraft.execute(requests);
      Test.stopTest();
      Assert.areEqual(RC_TestData.BULK_SIZE, results.size(), 'One result each');
      Assert.isTrue(results[0].isSuccess, 'Error: ' + results[0].errorMessage);
      Assert.areEqual(1, [SELECT COUNT() FROM Task], 'One task');
    }
  }

  @IsTest
  static void shouldSaveNothing_WhenDecisionChangedAfterTheDraft() {
    RC_TestData.useFixedSettings();
    RC_TestData.changeApplication(new RC_Application__c(Decision__c = 'Offer'));
    RC_SaveDraft.Request request;
    System.runAs(RC_TestData.getRecruiter()) {
      request = confirm(prepare('decision'));
    }
    RC_TestData.changeApplication(
      new RC_Application__c(Decision__c = 'Not Progressing')
    );
    System.runAs(RC_TestData.getRecruiter()) {
      Test.startTest();
      RC_SaveDraft.Result result = save(request);
      Test.stopTest();
      Assert.isTrue(
        result.errorMessage.contains('has changed since you saw the draft'),
        'Error: ' + result.errorMessage
      );
      Assert.areEqual(0, [SELECT COUNT() FROM Task], 'No task');
    }
  }
}
