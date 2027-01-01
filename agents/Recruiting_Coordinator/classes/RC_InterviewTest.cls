/** Tests scheduling, moving and cancelling interviews, as a recruiter with only the packaged permission set. */
@IsTest
private class RC_InterviewTest {
  @TestSetup
  static void setUp() {
    RC_TestData.createAll();
  }

  private static RC_CheckInterview.Request ask(String changeType) {
    RC_CheckInterview.Request request = new RC_CheckInterview.Request();
    request.changeType = changeType;
    request.reference = RC_TestData.CANDIDATE;
    request.interviewer = RC_TestData.getInterviewer().Id;
    request.day = RC_TestData.TUESDAY;
    request.startTime = '10:00';
    request.format = 'video';
    return request;
  }

  private static RC_CheckInterview.Result check(
    RC_CheckInterview.Request request
  ) {
    return RC_CheckInterview.execute(
      new List<RC_CheckInterview.Request>{ request }
    )[0];
  }

  private static RC_SaveInterview.Request confirm(
    String changeType,
    RC_CheckInterview.Result shown
  ) {
    RC_SaveInterview.Request request = new RC_SaveInterview.Request();
    request.changeType = changeType;
    request.reference = shown.targetId;
    request.interviewer = shown.interviewerId;
    request.day = shown.checkedDay;
    request.startTime = shown.checkedTime;
    request.minutes = shown.checkedMinutes;
    request.format = shown.checkedFormat;
    request.timeZone = shown.checkedZone;
    request.confirmedSummary = shown.summary;
    return request;
  }

  private static RC_SaveInterview.Result save(
    RC_SaveInterview.Request request
  ) {
    return RC_SaveInterview.execute(
      new List<RC_SaveInterview.Request>{ request }
    )[0];
  }

  private static RC_SaveInterview.Result schedule() {
    RC_CheckInterview.Result shown = check(ask('schedule'));
    Assert.isTrue(shown.isSuccess, 'Check: ' + shown.errorMessage);
    RC_SaveInterview.Result saved = save(confirm('schedule', shown));
    Assert.isTrue(saved.isSuccess, 'Save: ' + saved.errorMessage);
    return saved;
  }

  private static RC_Interview__c read(String interviewId) {
    return [
      SELECT
        Status__c,
        Start_Time__c,
        End_Time__c,
        Time_Zone__c,
        Format__c,
        Event_Id__c
      FROM RC_Interview__c
      WHERE Id = :interviewId
      LIMIT 1
    ];
  }

  private static Event readEvent(String eventId) {
    for (Event entry : RC_TestEvents.read()) {
      if (entry.Id == eventId) {
        return entry;
      }
    }
    return null;
  }

  @IsTest
  static void shouldShowDetailsAndSaveNothing_WhenChecked() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      Test.startTest();
      RC_CheckInterview.Result shown = check(ask('schedule'));
      Test.stopTest();
      Assert.isTrue(shown.isSuccess, 'Error: ' + shown.errorMessage);
      Assert.isTrue(
        shown.summary.contains(
          'When: Tue 7 Jan 2031, 10:00 to 10:45 (Europe/Paris time)'
        ),
        'Default length and time zone: ' + shown.summary
      );
      Assert.isTrue(
        shown.summary.contains(RC_TestData.CANDIDATE),
        'The candidate is named'
      );
      Assert.areEqual(
        0,
        [SELECT COUNT() FROM RC_Interview__c],
        'A check saves nothing'
      );
    }
  }

  @IsTest
  static void shouldCreateInterviewAndEvent_WhenConfirmed() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      Test.startTest();
      RC_SaveInterview.Result saved = schedule();
      Test.stopTest();
      RC_Interview__c interview = read(saved.interviewId);
      Assert.areEqual('Scheduled', interview.Status__c, 'Status');
      Assert.areEqual(
        RC_TestData.at(1, 10),
        interview.Start_Time__c,
        'Start in Paris time'
      );
      Assert.areEqual(RC_TestData.ZONE, interview.Time_Zone__c, 'Time zone');
      Event entry = readEvent(interview.Event_Id__c);
      Assert.areEqual(
        RC_TestData.getInterviewer().Id,
        entry.OwnerId,
        'The event is in the calendar of the interviewer'
      );
      Assert.areEqual(interview.Start_Time__c, entry.StartDateTime, 'Start');
      Assert.areEqual(interview.End_Time__c, entry.EndDateTime, 'End');
      Assert.isFalse(
        entry.Subject.contains(RC_TestData.CANDIDATE),
        'The candidate is not named in the calendar'
      );
      Assert.isTrue(
        saved.message.contains('No invitation or message was sent'),
        'Says that nothing was sent: ' + saved.message
      );
    }
  }

  @IsTest
  static void shouldInviteAndEmailNobody_WhenSaved() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      Test.startTest();
      Integer emailsBefore = Limits.getEmailInvocations();
      schedule();
      Assert.areEqual(
        emailsBefore,
        Limits.getEmailInvocations(),
        'No email is sent'
      );
      Test.stopTest();
    }
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM Event WHERE IsGroupEvent = TRUE],
      'Nobody is invited'
    );
  }

  @IsTest
  static void shouldRefuseSecondSave_WhenSameYesIsUsedTwice() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      RC_SaveInterview.Request request = confirm(
        'schedule',
        check(ask('schedule'))
      );
      Test.startTest();
      save(request);
      RC_SaveInterview.Result second = save(request);
      Test.stopTest();
      Assert.isFalse(second.isSuccess, 'The time is taken now');
      Assert.areEqual(
        1,
        [SELECT COUNT() FROM RC_Interview__c],
        'One interview'
      );
    }
  }

  @IsTest
  static void shouldSaveNothing_WhenTimeWasTakenAfterTheCheck() {
    RC_TestData.useFixedSettings();
    Id interviewerId = RC_TestData.getInterviewer().Id;
    RC_SaveInterview.Request request;
    System.runAs(RC_TestData.getRecruiter()) {
      request = confirm('schedule', check(ask('schedule')));
    }
    RC_TestData.createEvent(interviewerId, 1, 10, 'Busy');
    System.runAs(RC_TestData.getRecruiter()) {
      Test.startTest();
      RC_SaveInterview.Result result = save(request);
      Test.stopTest();
      Assert.isTrue(
        result.errorMessage.startsWith(
          'Nothing was changed. The interviewer is not free at that time.'
        ),
        'Checked again: ' + result.errorMessage
      );
      Assert.areEqual(0, [SELECT COUNT() FROM RC_Interview__c], 'No interview');
    }
  }

  @IsTest
  static void shouldSaveNothing_WhenTextDiffersFromWhatWasShown() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      RC_SaveInterview.Request request = confirm(
        'schedule',
        check(ask('schedule'))
      );
      request.startTime = '11:00';
      Test.startTest();
      RC_SaveInterview.Result result = save(request);
      Test.stopTest();
      Assert.areEqual(
        'Nothing was changed. Something has changed since you saw the details. Please ask again.',
        result.errorMessage,
        'Only what was shown can be saved'
      );
      Assert.areEqual(0, [SELECT COUNT() FROM RC_Interview__c], 'No interview');
    }
  }

  @IsTest
  static void shouldBookOnlyOne_WhenTwoWantTheSameTimeTogether() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      RC_SaveInterview.Request request = confirm(
        'schedule',
        check(ask('schedule'))
      );
      Test.startTest();
      List<RC_SaveInterview.Result> results = RC_SaveInterview.execute(
        new List<RC_SaveInterview.Request>{ request, request }
      );
      Test.stopTest();
      Assert.isTrue(results[0].isSuccess, 'First: ' + results[0].errorMessage);
      Assert.isFalse(results[1].isSuccess, 'Second is refused');
      Assert.areEqual(
        1,
        [SELECT COUNT() FROM RC_Interview__c],
        'One interview'
      );
    }
  }

  @IsTest
  static void shouldMoveInterviewAndEvent_WhenConfirmed() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      String interviewId = schedule().interviewId;
      RC_CheckInterview.Request request = ask('move');
      request.startTime = '10:30';
      request.format = '';
      Test.startTest();
      RC_CheckInterview.Result shown = check(request);
      Assert.isTrue(
        shown.isSuccess,
        'Overlaps only itself: ' + shown.errorMessage
      );
      RC_SaveInterview.Result saved = save(confirm('move', shown));
      Test.stopTest();
      Assert.isTrue(saved.isSuccess, 'Error: ' + saved.errorMessage);
      RC_Interview__c interview = read(interviewId);
      Assert.areEqual(
        RC_TestData.at(1, 10).addMinutes(30),
        interview.Start_Time__c,
        'New start'
      );
      Assert.areEqual('Video', interview.Format__c, 'The format stays');
      Event entry = readEvent(interview.Event_Id__c);
      Assert.areEqual(
        interview.Start_Time__c,
        entry.StartDateTime,
        'Event start'
      );
      Assert.areEqual(interview.End_Time__c, entry.EndDateTime, 'Event end');
      Assert.areEqual(1, RC_TestEvents.read().size(), 'No second event');
    }
  }

  @IsTest
  static void shouldCreateEvent_WhenMovedInterviewHasNone() {
    RC_TestData.useFixedSettings();
    Id interviewerId = RC_TestData.getInterviewer().Id;
    RC_Interview__c interview = RC_TestData.createInterview(
      interviewerId,
      2,
      14
    );
    System.runAs(RC_TestData.getRecruiter()) {
      RC_CheckInterview.Request request = ask('move');
      request.reference = interview.Name;
      Test.startTest();
      RC_SaveInterview.Result saved = save(confirm('move', check(request)));
      Test.stopTest();
      Assert.isTrue(saved.isSuccess, 'Error: ' + saved.errorMessage);
      Assert.isNotNull(
        readEvent(read(interview.Id).Event_Id__c),
        'The calendar has the interview now'
      );
    }
  }

  @IsTest
  static void shouldRefuseMove_WhenNothingChanges() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      schedule();
      Test.startTest();
      RC_CheckInterview.Result shown = check(ask('move'));
      Test.stopTest();
      Assert.isTrue(
        shown.errorMessage.endsWith('is already at that time.'),
        'Error: ' + shown.errorMessage
      );
    }
  }

  @IsTest
  static void shouldCancelInterviewAndFreeCalendar_WhenConfirmed() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      String interviewId = schedule().interviewId;
      RC_CheckInterview.Result shown = check(ask('cancel'));
      Test.startTest();
      RC_SaveInterview.Result saved = save(confirm('cancel', shown));
      Test.stopTest();
      Assert.isTrue(saved.isSuccess, 'Error: ' + saved.errorMessage);
      RC_Interview__c interview = read(interviewId);
      Assert.areEqual('Cancelled', interview.Status__c, 'Status');
      Event entry = readEvent(interview.Event_Id__c);
      Assert.isTrue(entry.Subject.startsWith('CANCELLED '), entry.Subject);
      Assert.areEqual('Free', entry.ShowAs, 'The time is free again');
      Assert.isTrue(check(ask('schedule')).isSuccess, 'It can be booked again');
    }
  }

  @IsTest
  static void shouldRefuseCancel_WhenAlreadyCancelled() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      schedule();
      RC_SaveInterview.Request request = confirm(
        'cancel',
        check(ask('cancel'))
      );
      Test.startTest();
      save(request);
      RC_SaveInterview.Result second = save(request);
      Test.stopTest();
      Assert.isTrue(
        second.errorMessage.contains(
          'is cancelled, so it can\'t be changed here'
        ),
        'Error: ' + second.errorMessage
      );
    }
  }

  @IsTest
  static void shouldNotTouchOtherEvent_WhenEventIdPointsElsewhere() {
    RC_TestData.useFixedSettings();
    Id interviewerId = RC_TestData.getInterviewer().Id;
    RC_TestData.createEvent(interviewerId, 3, 9, 'Busy');
    Event other = RC_TestEvents.read()[0];
    RC_Interview__c interview = RC_TestData.createInterview(
      interviewerId,
      1,
      10
    );
    update new RC_Interview__c(Id = interview.Id, Event_Id__c = other.Id);
    System.runAs(RC_TestData.getRecruiter()) {
      Test.startTest();
      RC_SaveInterview.Result saved = save(
        confirm('cancel', check(ask('cancel')))
      );
      Test.stopTest();
      Assert.isTrue(saved.isSuccess, 'Error: ' + saved.errorMessage);
    }
    Assert.areEqual(
      other.Subject,
      readEvent(other.Id).Subject,
      'An event that is not linked to the interview stays as it is'
    );
  }

  @IsTest
  static void shouldAnswerEachRequest_WhenManyAreChecked() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      List<RC_CheckInterview.Request> requests = new List<RC_CheckInterview.Request>();
      RC_CheckInterview.Request request = ask('schedule');
      for (Integer i = 0; i < RC_TestData.BULK_SIZE; i++) {
        requests.add(request);
      }
      Test.startTest();
      List<RC_CheckInterview.Result> results = RC_CheckInterview.execute(
        requests
      );
      Test.stopTest();
      Assert.areEqual(RC_TestData.BULK_SIZE, results.size(), 'One result each');
      for (RC_CheckInterview.Result result : results) {
        Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
      }
    }
  }

  @IsTest
  static void shouldSaveAll_WhenManyAreConfirmed() {
    RC_TestData.useFixedSettings();
    System.runAs(RC_TestData.getRecruiter()) {
      List<RC_CheckInterview.Request> requests = new List<RC_CheckInterview.Request>();
      Integer added = 0;
      for (Integer day = 1; added < RC_TestData.BULK_SIZE; day++) {
        Date wanted = RC_TestData.MONDAY.addDays(day);
        if (RC_Clock.getWeekday(wanted).startsWith('S')) {
          continue;
        }
        for (
          Integer quarter = 36;
          quarter < 68 &&
          added < RC_TestData.BULK_SIZE;
          quarter++
        ) {
          RC_CheckInterview.Request request = ask('schedule');
          request.day = String.valueOf(wanted);
          request.startTime = RC_Clock.formatMinutes(quarter * 15);
          request.minutes = '15';
          requests.add(request);
          added++;
        }
      }
      List<RC_SaveInterview.Request> confirmed = new List<RC_SaveInterview.Request>();
      for (
        RC_CheckInterview.Result shown : RC_CheckInterview.execute(requests)
      ) {
        confirmed.add(confirm('schedule', shown));
      }
      Test.startTest();
      List<RC_SaveInterview.Result> results = RC_SaveInterview.execute(
        confirmed
      );
      Test.stopTest();
      for (RC_SaveInterview.Result result : results) {
        Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
      }
      Assert.areEqual(
        RC_TestData.BULK_SIZE,
        [SELECT COUNT() FROM RC_Interview__c WHERE Event_Id__c != NULL],
        'Every interview has an event'
      );
    }
  }
}
