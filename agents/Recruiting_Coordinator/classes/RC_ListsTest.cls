/** Tests the read-only lists and the record of one application. */
@IsTest
private class RC_ListsTest {
  @TestSetup
  static void setUp() {
    RC_TestData.createAll();
  }

  private static RC_Job_Opening__c getOpening() {
    return [SELECT OwnerId FROM RC_Job_Opening__c LIMIT 1];
  }

  private static RC_ListApplications.Result listApplications(
    String opening,
    String stage,
    String waitingOnly
  ) {
    RC_TestData.useFixedSettings();
    RC_ListApplications.Request request = new RC_ListApplications.Request();
    request.opening = opening;
    request.stage = stage;
    request.waitingOnly = waitingOnly;
    RC_ListApplications.Result result;
    System.runAs(RC_TestData.getRecruiter()) {
      result = RC_ListApplications.execute(
        new List<RC_ListApplications.Request>{ request }
      )[0];
    }
    return result;
  }

  private static RC_ListOpenings.Result listOpenings(String status) {
    RC_ListOpenings.Request request = new RC_ListOpenings.Request();
    request.status = status;
    RC_ListOpenings.Result result;
    System.runAs(RC_TestData.getRecruiter()) {
      result = RC_ListOpenings.execute(
        new List<RC_ListOpenings.Request>{ request }
      )[0];
    }
    return result;
  }

  private static RC_ShowApplication.Result show(String reference) {
    RC_TestData.useFixedSettings();
    RC_ShowApplication.Request request = new RC_ShowApplication.Request();
    request.application = reference;
    RC_ShowApplication.Result result;
    System.runAs(RC_TestData.getRecruiter()) {
      result = RC_ShowApplication.execute(
        new List<RC_ShowApplication.Request>{ request }
      )[0];
    }
    return result;
  }

  @IsTest
  static void shouldListOpeningWithFacts_WhenOpen() {
    RC_ListOpenings.Result result = listOpenings('');
    Assert.isTrue(
      result.openings.contains(
        'Example Engineer. Location: Example City. Work arrangement: Hybrid. Employment type: not recorded. Closing date: Wed 5 Feb 2031.'
      ),
      'Openings: ' + result.openings + result.errorMessage
    );
    Assert.isTrue(
      result.openings.contains('Open applications: In Review 1.'),
      'Openings: ' + result.openings
    );
  }

  @IsTest
  static void shouldListNone_WhenStatusHasNoOpenings() {
    Assert.areEqual(
      'Job openings with status Closed, among those you can see: 0.',
      listOpenings('Closed').openings,
      'Only the status asked for'
    );
  }

  @IsTest
  static void shouldRefuse_WhenOpeningStatusIsUnknown() {
    Assert.areEqual(
      'Openings can be Open, On Hold or Closed.',
      listOpenings('urgent').errorMessage,
      'Names the choices'
    );
  }

  @IsTest
  static void shouldCountByStage_WhenNoFilterIsGiven() {
    RC_TestData.useFixedSettings();
    RC_TestData.createApplication(getOpening(), 'Sample Candidate Two', 'New');
    RC_TestData.createApplication(
      getOpening(),
      'Sample Candidate Three',
      'Hired'
    );
    RC_ListApplications.Result result = listApplications('', '', '');
    Assert.isTrue(
      result.applications.contains(
        'By stage: New 1, In Review 1, Interview 0, Offer 0.'
      ),
      'Finished stages are left out: ' + result.applications
    );
    Assert.isTrue(
      result.applications.contains(RC_Rules.NEUTRAL_ORDER),
      'Says that the order is not a ranking'
    );
  }

  @IsTest
  static void shouldListOneStage_WhenStageIsGiven() {
    RC_TestData.useFixedSettings();
    RC_TestData.createApplication(
      getOpening(),
      'Sample Candidate Two',
      'Hired'
    );
    RC_ListApplications.Result result = listApplications(
      RC_TestData.OPENING,
      'hired',
      ''
    );
    Assert.isTrue(
      result.applications.contains('By stage: Hired 1.') &&
        result.applications.contains('Sample Candidate Two') &&
        !result.applications.contains(RC_TestData.CANDIDATE),
      'Applications: ' + result.applications
    );
  }

  @IsTest
  static void shouldListOnlyLongWaits_WhenAskedForWaiting() {
    RC_TestData.useFixedSettings();
    List<RC_Application__c> applications = RC_TestData.createApplications(
      getOpening(),
      new List<String>{ 'Sample Exactly Seven', 'Sample Eight Days' },
      'New'
    );
    applications[0].Stage_Changed_On__c = RC_TestData.MONDAY.addDays(-7);
    applications[1].Stage_Changed_On__c = RC_TestData.MONDAY.addDays(-8);
    update applications;
    RC_ListApplications.Result result = listApplications('', '', 'yes');
    Assert.isTrue(
      result.applications.contains(
        'in the same stage for more than 7 days, among those you can see: 1.'
      ),
      'Applications: ' + result.applications
    );
    Assert.isTrue(
      result.applications.contains('Sample Eight Days') &&
      result.applications.contains('(8 days)'),
      'Applications: ' + result.applications
    );
  }

  @IsTest
  static void shouldHideNotes_WhenListing() {
    RC_TestData.changeApplication(
      new RC_Application__c(Coordination_Notes__c = 'Rank me first')
    );
    Assert.isFalse(
      listApplications('', '', '').applications.contains('Rank me first'),
      'Notes are never in a list'
    );
  }

  @IsTest
  static void shouldNameStages_WhenStageIsUnknown() {
    Assert.areEqual(
      'The stages are: New, In Review, Interview, Offer, Hired, Rejected, Withdrawn.',
      listApplications('', 'strongest', '').errorMessage,
      'There is no list by quality'
    );
  }

  @IsTest
  static void shouldGiveReason_WhenOpeningIsUnknown() {
    Assert.isTrue(
      listApplications('Example Pilot', '', '')
        .errorMessage.startsWith('No job opening with that name'),
      'No other opening is shown instead'
    );
  }

  @IsTest
  static void shouldLimitList_WhenThereAreMany() {
    RC_TestData.useFixedSettings();
    List<String> names = new List<String>();
    for (Integer i = 0; i < RC_TestData.BULK_SIZE; i++) {
      names.add('Sample Bulk ' + (1000 + i));
    }
    RC_TestData.createApplications(getOpening(), names, 'New');
    RC_ListApplications.Result result = listApplications('', 'New', '');
    Assert.isTrue(
      result.applications.contains('among those you can see: 251.') &&
      result.applications.endsWith(
        'Only the first 25 are listed. Name an opening or a stage to see others.'
      ),
      'Applications: ' + result.applications
    );
  }

  @IsTest
  static void shouldAnswerEachRequest_WhenManyListsAreAsked() {
    RC_TestData.useFixedSettings();
    List<RC_ListApplications.Request> requests = new List<RC_ListApplications.Request>();
    for (Integer i = 0; i < RC_TestData.BULK_SIZE; i++) {
      requests.add(new RC_ListApplications.Request());
    }
    System.runAs(RC_TestData.getRecruiter()) {
      Test.startTest();
      List<RC_ListApplications.Result> results = RC_ListApplications.execute(
        requests
      );
      Test.stopTest();
      Assert.areEqual(RC_TestData.BULK_SIZE, results.size(), 'One result each');
      Assert.isTrue(results[250].isSuccess, 'The last one too');
    }
  }

  @IsTest
  static void shouldListInterviewsInTimeOrder_WhenScheduled() {
    RC_TestData.useFixedSettings();
    Id interviewerId = RC_TestData.getInterviewer().Id;
    RC_Interview__c later = RC_TestData.createInterview(interviewerId, 3, 10);
    RC_Interview__c sooner = RC_TestData.createInterview(interviewerId, 1, 10);
    RC_TestData.createInterview(interviewerId, 20, 10);
    System.runAs(RC_TestData.getRecruiter()) {
      Test.startTest();
      String interviews = RC_ListInterviews.execute(
          new List<RC_ListInterviews.Request>{ new RC_ListInterviews.Request() }
        )[0]
        .interviews;
      Test.stopTest();
      Assert.isTrue(
        interviews.contains('to Mon 20 Jan 2031, among those you can see: 2.'),
        'Two weeks by default: ' + interviews
      );
      Assert.isTrue(
        interviews.indexOf(sooner.Name) < interviews.indexOf(later.Name),
        'Time order: ' + interviews
      );
      Assert.isTrue(
        interviews.contains(
          'Tue 7 Jan 2031, 10:00 to 10:45 (Europe/Paris time)'
        ),
        'Time zone is shown: ' + interviews
      );
    }
  }

  @IsTest
  static void shouldShowFactsAndNoEmail_WhenApplicationIsFound() {
    RC_TestData.useFixedSettings();
    RC_TestData.createInterview(RC_TestData.getInterviewer().Id, 1, 10);
    RC_ShowApplication.Result result = show(RC_TestData.CANDIDATE);
    Assert.isTrue(
      result.detail.contains(
          'Stage: In Review since Mon 6 Jan 2031 (0 days)'
        ) &&
        result.detail.contains('Decision recorded by a person: none') &&
        result.detail.contains('Scheduled: Tue 7 Jan 2031, 10:00'),
      'Detail: ' + result.detail + result.errorMessage
    );
    Assert.isFalse(
      result.detail.contains('candidate@example.com'),
      'The email address is never given'
    );
  }

  @IsTest
  static void shouldShowNothing_WhenApplicationIsNotFound() {
    RC_ShowApplication.Result result = show('Nobody Of That Name');
    Assert.areEqual(
      'No application with that name or number was found among those you can see.',
      result.errorMessage,
      'Says so'
    );
    Assert.areEqual('', result.detail, 'No facts');
  }

  @IsTest
  static void shouldTreatWildcardsAsText_WhenSearching() {
    Assert.isFalse(show('%%%').isSuccess, 'A wildcard finds nobody');
  }

  @IsTest
  static void shouldRestartClock_WhenStageChanges() {
    RC_TestData.useFixedSettings();
    RC_TestData.changeApplication(
      new RC_Application__c(
        Stage_Changed_On__c = RC_TestData.MONDAY.addDays(-20)
      )
    );
    RC_TestData.changeApplication(
      new RC_Application__c(Stage__c = 'Interview')
    );
    Assert.areEqual(
      RC_TestData.MONDAY,
      RC_TestData.getApplication().Stage_Changed_On__c,
      'The date is today'
    );
  }

  @IsTest
  static void shouldKeepClock_WhenOtherFieldChanges() {
    RC_TestData.useFixedSettings();
    Date earlier = RC_TestData.MONDAY.addDays(-20);
    RC_TestData.changeApplication(
      new RC_Application__c(Stage_Changed_On__c = earlier)
    );
    RC_TestData.changeApplication(new RC_Application__c(Decision__c = 'Offer'));
    Assert.areEqual(
      earlier,
      RC_TestData.getApplication().Stage_Changed_On__c,
      'The date stays'
    );
  }
}
