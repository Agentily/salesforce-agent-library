/** Tests what users can't do without the permission set, or with only that. */
@IsTest
private class RC_AccessTest {
  @TestSetup
  static void setUp() {
    RC_TestData.createAll();
  }

  /** Needs its own user, because the recruiter in the test data has the permission set. */
  private static User createOutsider(String permissionSetName) {
    User person;
    System.runAs(new User(Id = UserInfo.getUserId())) {
      person = RC_TestData.createUser('Outsider Example', permissionSetName);
    }
    return person;
  }

  @IsTest
  static void shouldExplainPlainly_WhenListingWithoutAccess() {
    System.runAs(createOutsider(null)) {
      Assert.areEqual(
        RC_Rules.UNAVAILABLE,
        RC_ListOpenings.execute(
            new List<RC_ListOpenings.Request>{ new RC_ListOpenings.Request() }
          )[0]
          .errorMessage,
        'Openings'
      );
      Assert.areEqual(
        RC_Rules.UNAVAILABLE,
        RC_ListApplications.execute(
            new List<RC_ListApplications.Request>{
              new RC_ListApplications.Request()
            }
          )[0]
          .errorMessage,
        'Applications'
      );
      Assert.areEqual(
        RC_Rules.UNAVAILABLE,
        RC_ListInterviews.execute(
            new List<RC_ListInterviews.Request>{
              new RC_ListInterviews.Request()
            }
          )[0]
          .errorMessage,
        'Interviews'
      );
    }
  }

  @IsTest
  static void shouldExplainPlainly_WhenReadingOneWithoutAccess() {
    RC_ShowApplication.Request request = new RC_ShowApplication.Request();
    request.application = RC_TestData.CANDIDATE;
    RC_PrepareDraft.Request draft = new RC_PrepareDraft.Request();
    draft.application = RC_TestData.CANDIDATE;
    draft.kind = 'received';
    RC_WriteReply.Request reply = new RC_WriteReply.Request();
    reply.opening = RC_TestData.OPENING;
    reply.facts = 'location';
    System.runAs(createOutsider(null)) {
      Assert.areEqual(
        RC_Rules.UNAVAILABLE,
        RC_ShowApplication.execute(
            new List<RC_ShowApplication.Request>{ request }
          )[0]
          .errorMessage,
        'One application'
      );
      Assert.areEqual(
        RC_Rules.UNAVAILABLE,
        RC_PrepareDraft.execute(new List<RC_PrepareDraft.Request>{ draft })[0]
          .errorMessage,
        'Draft'
      );
      Assert.areEqual(
        RC_Rules.UNAVAILABLE,
        RC_WriteReply.execute(new List<RC_WriteReply.Request>{ reply })[0]
          .errorMessage,
        'Reply'
      );
    }
  }

  @IsTest
  static void shouldSaveNothing_WhenUserHasNoAccess() {
    RC_TestData.useFixedSettings();
    RC_SaveInterview.Request interview = new RC_SaveInterview.Request();
    interview.changeType = 'schedule';
    interview.reference = RC_TestData.CANDIDATE;
    RC_SaveDraft.Request draft = new RC_SaveDraft.Request();
    draft.application = RC_TestData.CANDIDATE;
    draft.kind = 'received';
    RC_CheckInterview.Request check = new RC_CheckInterview.Request();
    check.changeType = 'schedule';
    check.reference = RC_TestData.CANDIDATE;
    System.runAs(createOutsider(null)) {
      Assert.areEqual(
        RC_Rules.UNAVAILABLE,
        RC_CheckInterview.execute(
            new List<RC_CheckInterview.Request>{ check }
          )[0]
          .errorMessage,
        'Interview check'
      );
      Assert.areEqual(
        'Nothing was changed. ' + RC_Rules.UNAVAILABLE,
        RC_SaveInterview.execute(
            new List<RC_SaveInterview.Request>{ interview }
          )[0]
          .errorMessage,
        'Interview'
      );
      Assert.areEqual(
        'The draft was not saved. ' + RC_Rules.UNAVAILABLE,
        RC_SaveDraft.execute(new List<RC_SaveDraft.Request>{ draft })[0]
          .errorMessage,
        'Draft'
      );
    }
  }

  @IsTest
  static void shouldFindNothing_WhenRecordsAreNotShared() {
    RC_ShowApplication.Request request = new RC_ShowApplication.Request();
    request.application = RC_TestData.CANDIDATE;
    System.runAs(createOutsider(RC_TestData.ACCESS)) {
      Assert.isTrue(
        RC_ShowApplication.execute(
            new List<RC_ShowApplication.Request>{ request }
          )[0]
          .errorMessage.startsWith('No application with that name'),
        'Applications are private'
      );
    }
  }

  /** Can read and change the records, but may not create events or tasks. */
  private static User createDataManager() {
    User person = createOutsider('RC_Recruiting_Data_Manager');
    update new RC_Job_Opening__c(
      Id = RC_TestData.getApplication().Job_Opening__c,
      OwnerId = person.Id
    );
    RC_TestData.changeApplication(new RC_Application__c(OwnerId = person.Id));
    return person;
  }

  @IsTest
  static void shouldExplainPlainly_WhenUserMayNotCreateTasks() {
    RC_TestData.useFixedSettings();
    System.runAs(createDataManager()) {
      RC_PrepareDraft.Request wanted = new RC_PrepareDraft.Request();
      wanted.application = RC_TestData.CANDIDATE;
      wanted.kind = 'received';
      RC_PrepareDraft.Result shown = RC_PrepareDraft.execute(
        new List<RC_PrepareDraft.Request>{ wanted }
      )[0];
      Assert.isTrue(shown.isSuccess, 'Draft: ' + shown.errorMessage);
      RC_SaveDraft.Request confirmed = new RC_SaveDraft.Request();
      confirmed.application = shown.applicationId;
      confirmed.kind = shown.checkedKind;
      confirmed.confirmedProposal = shown.proposal;
      Test.startTest();
      RC_SaveDraft.Result result = RC_SaveDraft.execute(
        new List<RC_SaveDraft.Request>{ confirmed }
      )[0];
      Test.stopTest();
      Assert.isFalse(result.isSuccess, 'Nothing is saved');
      Assert.areEqual(
        'The draft was not saved. Salesforce did not accept the task. Ask your administrator to check your access to tasks.',
        result.errorMessage,
        'Plain message'
      );
    }
  }

  @IsTest
  static void shouldUndoInterview_WhenUserMayNotCreateEvents() {
    RC_TestData.useFixedSettings();
    Id interviewerId = RC_TestData.getInterviewer().Id;
    User person = createDataManager();
    System.runAs(person) {
      RC_CheckInterview.Request wanted = new RC_CheckInterview.Request();
      wanted.changeType = 'schedule';
      wanted.reference = RC_TestData.CANDIDATE;
      wanted.interviewer = interviewerId;
      wanted.day = RC_TestData.TUESDAY;
      wanted.startTime = '10:00';
      wanted.format = 'Phone';
      RC_CheckInterview.Result shown = RC_CheckInterview.execute(
        new List<RC_CheckInterview.Request>{ wanted }
      )[0];
      Assert.isTrue(shown.isSuccess, 'Check: ' + shown.errorMessage);
      RC_SaveInterview.Request confirmed = new RC_SaveInterview.Request();
      confirmed.changeType = wanted.changeType;
      confirmed.reference = shown.targetId;
      confirmed.interviewer = shown.interviewerId;
      confirmed.day = shown.checkedDay;
      confirmed.startTime = shown.checkedTime;
      confirmed.format = shown.checkedFormat;
      confirmed.confirmedSummary = shown.summary;
      Test.startTest();
      RC_SaveInterview.Result result = RC_SaveInterview.execute(
        new List<RC_SaveInterview.Request>{ confirmed }
      )[0];
      Test.stopTest();
      Assert.isTrue(
        result.errorMessage.startsWith(
          'Nothing was changed. Salesforce did not accept the change.'
        ),
        'Plain message: ' + result.errorMessage
      );
      Assert.areEqual(
        0,
        [SELECT COUNT() FROM RC_Interview__c],
        'No interview without an event'
      );
    }
  }

  @IsTest
  static void shouldNotChangeStageOrDecision_WhenUserHasOnlyAgentAccess() {
    RC_Application__c application = RC_TestData.getApplication();
    System.runAs(RC_TestData.getRecruiter()) {
      try {
        Database.update(
          new RC_Application__c(
            Id = application.Id,
            Stage__c = 'Rejected',
            Decision__c = 'Not Progressing'
          ),
          AccessLevel.USER_MODE
        );
        Assert.fail('The agent permission set must not allow this');
      } catch (Exception expected) {
        Assert.areEqual(
          'In Review',
          RC_TestData.getApplication().Stage__c,
          'The stage is the same'
        );
      }
    }
  }
}
