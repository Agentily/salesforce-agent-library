/** Tests what stops an interview, and how free times and dates are given. */
@IsTest
private class RC_InterviewRulesTest {
  @TestSetup
  static void setUp() {
    RC_TestData.createAll();
  }

  private static RC_CheckInterview.Request ask() {
    RC_CheckInterview.Request request = new RC_CheckInterview.Request();
    request.changeType = 'schedule';
    request.reference = RC_TestData.CANDIDATE;
    request.interviewer = RC_TestData.getInterviewer().Id;
    request.day = RC_TestData.TUESDAY;
    request.startTime = '10:00';
    request.format = 'Phone';
    return request;
  }

  private static RC_CheckInterview.Result check(
    RC_CheckInterview.Request request
  ) {
    RC_TestData.useFixedSettings();
    RC_CheckInterview.Result result;
    System.runAs(RC_TestData.getRecruiter()) {
      result = RC_CheckInterview.execute(
        new List<RC_CheckInterview.Request>{ request }
      )[0];
    }
    return result;
  }

  private static void assertRefused(
    RC_CheckInterview.Request request,
    String expected
  ) {
    RC_CheckInterview.Result result = check(request);
    Assert.isFalse(result.isSuccess, 'Must be refused: ' + expected);
    Assert.isTrue(
      result.errorMessage.contains(expected),
      'Expected "' + expected + '" but got: ' + result.errorMessage
    );
    Assert.areEqual('', result.summary, 'Nothing to confirm');
  }

  private static RC_FindTimes.Result findTimes(RC_FindTimes.Request request) {
    RC_TestData.useFixedSettings();
    RC_FindTimes.Result result;
    System.runAs(RC_TestData.getRecruiter()) {
      result = RC_FindTimes.execute(
        new List<RC_FindTimes.Request>{ request }
      )[0];
    }
    return result;
  }

  @IsTest
  static void shouldOfferFreeTimesWithoutReason_WhenCalendarIsBusy() {
    RC_TestData.useFixedSettings();
    RC_TestData.createEvent(RC_TestData.getInterviewer().Id, 1, 10, 'Busy');
    RC_CheckInterview.Result result = check(ask());
    Assert.isTrue(
      result.errorMessage.startsWith(
        'The interviewer is not free at that time.\nFree start times for 45 minutes (Europe/Paris time):\nTue 7 Jan 2031: 09:00, 11:00, 11:30'
      ),
      'Error: ' + result.errorMessage
    );
    Assert.isFalse(
      result.errorMessage.contains('Secret'),
      'Never says what the time is taken by'
    );
  }

  @IsTest
  static void shouldIgnoreEvent_WhenItIsShownAsFree() {
    RC_TestData.useFixedSettings();
    RC_TestData.createEvent(RC_TestData.getInterviewer().Id, 1, 10, 'Free');
    RC_CheckInterview.Result result = check(ask());
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
  }

  @IsTest
  static void shouldRefuse_WhenDayHasAllDayEvent() {
    RC_TestData.useFixedSettings();
    insert new Event(
      OwnerId = RC_TestData.getInterviewer().Id,
      Subject = 'Example day off',
      IsAllDayEvent = true,
      ActivityDate = RC_TestData.MONDAY.addDays(1),
      DurationInMinutes = 1440,
      ShowAs = 'OutOfOffice'
    );
    assertRefused(ask(), 'Nothing is free on Tue 7 Jan 2031. Free start times');
  }

  @IsTest
  static void shouldRefuse_WhenInterviewerHasInterviewWithoutEvent() {
    RC_TestData.useFixedSettings();
    User recruiter = RC_TestData.getRecruiter();
    Id interviewerId = RC_TestData.getInterviewer().Id;
    RC_Interview__c interview = RC_TestData.createInterview(
      interviewerId,
      1,
      10
    );
    RC_Job_Opening__c opening = [
      SELECT OwnerId
      FROM RC_Job_Opening__c
      LIMIT 1
    ];
    RC_TestData.createApplication(opening, 'Sample Candidate Two', 'New');
    Assert.areNotEqual(recruiter.Id, interview.Id, 'Setup');
    RC_CheckInterview.Request request = ask();
    request.reference = 'Sample Candidate Two';
    assertRefused(request, 'The interviewer is not free at that time.');
  }

  @IsTest
  static void shouldRefuse_WhenCandidateHasOtherInterviewThen() {
    RC_TestData.useFixedSettings();
    RC_TestData.createInterview(RC_TestData.getRecruiter().Id, 1, 10);
    assertRefused(ask(), 'The candidate already has interview INT-');
  }

  @IsTest
  static void shouldRefuse_WhenDayIsNotWorked() {
    RC_CheckInterview.Request request = ask();
    request.day = '2031-01-11';
    assertRefused(
      request,
      'outside the interview hours: Mon, Tue, Wed, Thu, Fri, 09:00 to 17:00 (Europe/Paris time)'
    );
  }

  @IsTest
  static void shouldRefuse_WhenInterviewEndsTooLate() {
    RC_CheckInterview.Request request = ask();
    request.startTime = '16:30';
    assertRefused(request, 'outside the interview hours');
  }

  @IsTest
  static void shouldRefuse_WhenNoticeIsTooShort() {
    RC_CheckInterview.Request request = ask();
    request.day = '2031-01-06';
    assertRefused(request, 'at least 4 hours ahead');
  }

  @IsTest
  static void shouldRefuse_WhenTimeIsPast() {
    RC_CheckInterview.Request request = ask();
    request.day = '2031-01-03';
    assertRefused(request, 'That time is in the past.');
  }

  @IsTest
  static void shouldRefuse_WhenTooFarAhead() {
    RC_CheckInterview.Request request = ask();
    request.day = '2031-06-03';
    assertRefused(request, 'up to 60 days ahead');
  }

  @IsTest
  static void shouldRefuse_WhenStartIsNotOnFiveMinutes() {
    RC_CheckInterview.Request request = ask();
    request.startTime = '10:02';
    assertRefused(request, 'multiple of 5 minutes');
  }

  @IsTest
  static void shouldAskForDay_WhenDateDoesNotExist() {
    RC_CheckInterview.Request request = ask();
    request.day = '2031-02-30';
    assertRefused(request, 'Which date?');
  }

  @IsTest
  static void shouldAskForTime_WhenMissing() {
    RC_CheckInterview.Request request = ask();
    request.startTime = 'None';
    assertRefused(request, 'What time does the interview start?');
  }

  @IsTest
  static void shouldAskForFormat_WhenMissing() {
    RC_CheckInterview.Request request = ask();
    request.format = null;
    assertRefused(request, 'Choose one: Phone, Video, On site.');
  }

  @IsTest
  static void shouldRefuse_WhenLengthIsTooLong() {
    RC_CheckInterview.Request request = ask();
    request.minutes = '600';
    assertRefused(request, 'An interview lasts 15 to 240 minutes');
  }

  @IsTest
  static void shouldRefuse_WhenChangeTypeIsUnknown() {
    RC_CheckInterview.Request request = ask();
    request.changeType = 'hire';
    assertRefused(request, 'can be scheduled, moved or cancelled');
  }

  @IsTest
  static void shouldRefuse_WhenTimeZoneIsUnknown() {
    RC_CheckInterview.Request request = ask();
    request.timeZone = 'Mars/Base';
    assertRefused(request, 'That time zone was not recognised.');
  }

  @IsTest
  static void shouldShowBothZones_WhenInterviewerIsElsewhere() {
    RC_CheckInterview.Request request = ask();
    request.startTime = '23:00';
    request.timeZone = 'Pacific/Kiritimati';
    RC_CheckInterview.Result result = check(request);
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    Assert.isTrue(
      result.summary.contains(
        'When: Tue 7 Jan 2031, 23:00 to 23:45 (Pacific/Kiritimati time), which is '
      ),
      'Summary: ' + result.summary
    );
  }

  @IsTest
  static void shouldRefuse_WhenStageIsClosed() {
    RC_TestData.useFixedSettings();
    RC_TestData.changeApplication(new RC_Application__c(Stage__c = 'Rejected'));
    assertRefused(ask(), 'is in the stage Rejected, so no interview');
  }

  @IsTest
  static void shouldRefuse_WhenOpeningIsClosed() {
    RC_Job_Opening__c opening = [SELECT Id FROM RC_Job_Opening__c LIMIT 1];
    opening.Status__c = 'Closed';
    update opening;
    assertRefused(ask(), 'is closed, so no interview');
  }

  @IsTest
  static void shouldFindNobody_WhenCandidateIsDescribedByQuality() {
    RC_CheckInterview.Request request = ask();
    request.reference = 'the strongest candidate';
    assertRefused(request, 'No application with that name or number was found');
  }

  @IsTest
  static void shouldAskWhoIsMeant_WhenNamesAreAlike() {
    RC_TestData.useFixedSettings();
    RC_Job_Opening__c opening = [
      SELECT OwnerId
      FROM RC_Job_Opening__c
      LIMIT 1
    ];
    RC_TestData.createApplication(opening, 'Sample Candidate Two', 'New');
    RC_CheckInterview.Request request = ask();
    request.reference = 'sample candidate';
    assertRefused(request, 'More than one application fits: APP-');
  }

  @IsTest
  static void shouldFindApplication_WhenNumberIsWrittenLoosely() {
    RC_TestData.useFixedSettings();
    RC_CheckInterview.Request request = ask();
    request.reference =
      'app ' + Integer.valueOf(RC_TestData.getApplication().Name.substring(4));
    RC_CheckInterview.Result result = check(request);
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
  }

  @IsTest
  static void shouldRefuse_WhenInterviewerIsUnknown() {
    RC_CheckInterview.Request request = ask();
    request.interviewer = 'Nobody Of That Name';
    assertRefused(request, 'No interviewer with that name');
  }

  @IsTest
  static void shouldRefuseMove_WhenThereIsNoInterview() {
    RC_CheckInterview.Request request = ask();
    request.changeType = 'move';
    assertRefused(request, 'has no coming interview.');
  }

  @IsTest
  static void shouldRefuseMove_WhenInterviewIsPast() {
    RC_TestData.useFixedSettings();
    RC_Interview__c interview = RC_TestData.createInterview(
      RC_TestData.getInterviewer().Id,
      -3,
      10
    );
    RC_CheckInterview.Request request = ask();
    request.changeType = 'move';
    request.reference = interview.Name;
    assertRefused(request, 'has already started');
  }

  @IsTest
  static void shouldAskWhichInterview_WhenThereAreTwo() {
    RC_TestData.useFixedSettings();
    Id interviewerId = RC_TestData.getInterviewer().Id;
    RC_TestData.createInterview(interviewerId, 1, 10);
    RC_TestData.createInterview(interviewerId, 2, 10);
    RC_CheckInterview.Request request = ask();
    request.changeType = 'cancel';
    assertRefused(request, 'More than one interview fits: INT-');
  }

  @IsTest
  static void shouldListFreeTimes_WhenAskedForADay() {
    RC_TestData.useFixedSettings();
    RC_TestData.createEvent(RC_TestData.getInterviewer().Id, 1, 9, 'Busy');
    RC_FindTimes.Request request = new RC_FindTimes.Request();
    request.interviewer = RC_TestData.getInterviewer().Id;
    request.day = RC_TestData.TUESDAY;
    request.minutes = '60';
    RC_FindTimes.Result result = findTimes(request);
    Assert.isTrue(
      result.freeTimes.endsWith(
        'Free start times for 60 minutes (Europe/Paris time):\nTue 7 Jan 2031: 10:00, 10:30, 11:00, 11:30, 12:00, 12:30, 13:00, 13:30, 14:00, 14:30, 15:00, 15:30, 16:00'
      ),
      'Times: ' + result.freeTimes + result.errorMessage
    );
  }

  @IsTest
  static void shouldListNextDays_WhenNoDayIsGiven() {
    RC_FindTimes.Request request = new RC_FindTimes.Request();
    request.interviewer = 'me';
    RC_FindTimes.Result result = findTimes(request);
    Assert.isTrue(
      result.freeTimes.contains('Mon 6 Jan 2031: 12:00, 12:30'),
      'Notice is respected today: ' + result.freeTimes + result.errorMessage
    );
  }

  @IsTest
  static void shouldGiveReason_WhenInterviewerIsMissing() {
    RC_FindTimes.Result result = findTimes(new RC_FindTimes.Request());
    Assert.areEqual(
      'Which interviewer? Give a name or a number.',
      result.errorMessage,
      'Asks who is meant'
    );
  }

  @IsTest
  static void shouldListDatesAndRules_WhenOptionsAreRead() {
    RC_TestData.useFixedSettings();
    RC_InterviewOptions.Request request = new RC_InterviewOptions.Request();
    request.days = '2';
    Test.startTest();
    RC_InterviewOptions.Result result = RC_InterviewOptions.execute(
      new List<RC_InterviewOptions.Request>{ request }
    )[0];
    Test.stopTest();
    Assert.isTrue(
      result.options.startsWith(
        'Today is Mon 6 Jan 2031.\nDates: Mon 6 Jan 2031 = 2031-01-06; Tue 7 Jan 2031 = 2031-01-07\n'
      ),
      'Options: ' + result.options
    );
    Assert.isTrue(
      result.options.endsWith(
        'Default length: 45 minutes.\nFormats: Phone, Video, On site.'
      ),
      'Options: ' + result.options
    );
  }

  @IsTest
  static void shouldExplainSetup_WhenSettingIsWrong() {
    RC_TestData.useFixedSettings();
    RC_Rules.setting.Open_Time__c = 'early';
    Test.startTest();
    RC_InterviewOptions.Result result = RC_InterviewOptions.execute(
      new List<RC_InterviewOptions.Request>{ new RC_InterviewOptions.Request() }
    )[0];
    Test.stopTest();
    Assert.areEqual(RC_Rules.SETUP_PROBLEM, result.errorMessage, 'Reason');
    Assert.areEqual('', result.options, 'No rules are made up');
  }

  @IsTest
  static void shouldRefuseTime_WhenClocksSkipIt() {
    Datetime skipped = RC_Clock.toInstant(
      Date.newInstance(2031, 3, 30),
      150,
      TimeZone.getTimeZone(RC_TestData.ZONE)
    );
    Assert.isNull(skipped, '02:30 does not exist on that day in Paris');
  }
}
