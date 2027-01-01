/** Tests for the meeting actions of Website_Lead_Concierge. */
@IsTest
private class WL_MeetingTest {
  private static final Integer BULK_SIZE = 251;
  private static final String CLOSED = 'Meetings cannot be booked online right now.';

  private static WL_CheckMeeting.Request buildCheck(
    String bookingKey,
    String day,
    String startTime,
    String timeZone
  ) {
    WL_CheckMeeting.Request request = new WL_CheckMeeting.Request();
    request.bookingKey = bookingKey;
    request.day = day;
    request.startTime = startTime;
    request.timeZone = timeZone;
    return request;
  }

  private static WL_CheckMeeting.Result checkMeeting(
    String bookingKey,
    String day,
    String startTime,
    String timeZone
  ) {
    return WL_CheckMeeting.execute(
      new List<WL_CheckMeeting.Request>{
        buildCheck(bookingKey, day, startTime, timeZone)
      }
    )[0];
  }

  private static WL_BookMeeting.Result book(
    String bookingKey,
    String startCode
  ) {
    WL_BookMeeting.Request request = new WL_BookMeeting.Request();
    request.bookingKey = bookingKey;
    request.startCode = startCode;
    return WL_BookMeeting.execute(
      new List<WL_BookMeeting.Request>{ request }
    )[0];
  }

  private static WL_FindSlots.Result findSlots(
    String bookingKey,
    String day,
    String timeZone
  ) {
    WL_FindSlots.Request request = new WL_FindSlots.Request();
    request.bookingKey = bookingKey;
    request.day = day;
    request.timeZone = timeZone;
    return WL_FindSlots.execute(new List<WL_FindSlots.Request>{ request })[0];
  }

  /** 10:00 in New York on the free day. */
  private static Datetime tenOclock() {
    return Datetime.newInstanceGmt(2031, 1, 7, 15, 0, 0);
  }

  private static String codeOf(Datetime startAt) {
    return String.valueOf(startAt.getTime());
  }

  private static Integer countMeetings() {
    return [
      SELECT COUNT()
      FROM Event
      WHERE Subject LIKE 'Website meeting%'
    ];
  }

  // ---- Free times ----

  @IsTest
  static void shouldHideBusyTimeWithoutReason_WhenListingFreeTimes() {
    WL_TestData.configure();
    String bookingKey = WL_TestData.createEnquiries(1)[0];
    WL_TestData.createBusyTime(tenOclock());
    String slots = findSlots(bookingKey, WL_TestData.FREE_DAY, '').slotsSummary;
    Assert.isTrue(
      slots.contains('Tue 7 Jan 2031: 09:00, 09:30, 10:30, 11:00'),
      'The busy time is left out: ' + slots
    );
    Assert.isFalse(slots.contains('Secret'), 'The reason is never given');
    Assert.isTrue(
      slots.contains('Free start times in America/New_York time:'),
      'The time zone is stated: ' + slots
    );
  }

  @IsTest
  static void shouldShowBothZones_WhenVisitorNamesAZone() {
    WL_TestData.configure();
    String bookingKey = WL_TestData.createEnquiries(1)[0];
    String slots = findSlots(bookingKey, WL_TestData.FREE_DAY, 'Europe/Paris')
      .slotsSummary;
    Assert.isTrue(
      slots.contains('09:00 (Tue 7 Jan 2031, 15:00)'),
      'Both times are shown: ' + slots
    );
  }

  @IsTest
  static void shouldOfferNextDays_WhenDayIsClosed() {
    WL_TestData.configure();
    String bookingKey = WL_TestData.createEnquiries(1)[0];
    String slots = findSlots(bookingKey, '2031-01-11', '').slotsSummary;
    Assert.isTrue(
      slots.contains('Nothing is free on Sat 11 Jan 2031.'),
      'The day is closed: ' + slots
    );
    Assert.isTrue(
      slots.contains('Mon 13 Jan 2031: 09:00'),
      'The next open day is offered: ' + slots
    );
  }

  @IsTest
  static void shouldBlockWholeDay_WhenAllDayEventExists() {
    WL_TestData.configure();
    String bookingKey = WL_TestData.createEnquiries(1)[0];
    insert new Event(
      Subject = 'Closed',
      OwnerId = UserInfo.getUserId(),
      IsAllDayEvent = true,
      ActivityDate = Date.newInstance(2031, 1, 7),
      DurationInMinutes = 1440,
      ShowAs = 'OutOfOffice'
    );
    Assert.isTrue(
      findSlots(bookingKey, WL_TestData.FREE_DAY, '')
        .slotsSummary.contains('Nothing is free on Tue 7 Jan 2031.'),
      'An all-day event closes the day'
    );
  }

  @IsTest
  static void shouldExplainAndOfferTimes_WhenDayIsPast() {
    WL_TestData.configure();
    String bookingKey = WL_TestData.createEnquiries(1)[0];
    Assert.isTrue(
      findSlots(bookingKey, '2030-01-07', '')
        .slotsSummary.contains(
          'Meetings can be booked from today up to 30 days ahead. These are the next free times instead.'
        ),
      'The reason is given'
    );
  }

  @IsTest
  static void shouldExplain_WhenZoneIsUnknown() {
    WL_TestData.configure();
    String bookingKey = WL_TestData.createEnquiries(1)[0];
    Assert.isTrue(
      findSlots(bookingKey, '', 'Atlantis')
        .slotsSummary.contains('I did not recognise that time zone.'),
      'An unknown zone is not treated as GMT'
    );
  }

  // ---- Meetings switched off ----

  @IsTest
  static void shouldRefuseEverything_WhenCalendarOwnerIsBlank() {
    WL_TestData.configure();
    String bookingKey = WL_TestData.createEnquiries(1)[0];
    WL_Rules.setting.Calendar_Owner__c = null;
    Assert.areEqual(
      CLOSED,
      findSlots(bookingKey, '', '').errorMessage,
      'No free times, and no internals'
    );
    Assert.areEqual(
      CLOSED,
      checkMeeting(bookingKey, WL_TestData.FREE_DAY, '10:00', '').errorMessage,
      'No check'
    );
    Assert.areEqual(
      CLOSED,
      book(bookingKey, codeOf(tenOclock())).errorMessage,
      'No booking'
    );
    Assert.areEqual(0, countMeetings(), 'Nothing is booked');
  }

  @IsTest
  static void shouldBeOff_WhenCalendarOwnerIsUnknown() {
    WL_TestData.configure();
    WL_Rules.setting.Calendar_Owner__c = 'nobody.wl@example.com';
    Assert.areEqual(
      CLOSED,
      findSlots('key0', '', '').errorMessage,
      'Meetings stay off'
    );
  }

  @IsTest
  static void shouldBeOff_WhenHoursAreInvalid() {
    WL_TestData.configure();
    WL_Rules.setting.Open_Time__c = '25:00';
    Assert.areEqual(
      CLOSED,
      findSlots('key0', '', '').errorMessage,
      'Meetings stay off'
    );
  }

  // ---- Checking a time ----

  @IsTest
  static void shouldRefuseWithAlternatives_WhenTimeIsNotPossible() {
    WL_TestData.configure();
    String bookingKey = WL_TestData.createEnquiries(1)[0];
    Map<String, String> reasonsByTime = new Map<String, String>{
      '2031-01-06 09:30' => 'Meetings need at least 2 hours notice.',
      '2031-01-03 10:00' => 'That time is in the past.',
      '2031-03-03 10:00' => 'Meetings can be booked up to 30 days ahead.',
      '2031-01-11 10:00' => 'That is outside meeting hours',
      '2031-01-07 17:00' => 'That is outside meeting hours',
      '2031-01-07 10:10' => 'Meetings start every 30 minutes from 09:00',
      '2031-02-30 10:00' => 'That is not a valid date.',
      '2031-01-07 noon' => 'That is not a valid time.'
    };
    for (String wanted : reasonsByTime.keySet()) {
      List<String> parts = wanted.split(' ');
      WL_CheckMeeting.Result result = checkMeeting(
        bookingKey,
        parts[0],
        parts[1],
        ''
      );
      Assert.isFalse(result.isSuccess, 'Should be refused: ' + wanted);
      Assert.isTrue(
        result.errorMessage.startsWith(reasonsByTime.get(wanted)),
        wanted + ' gave: ' + result.errorMessage
      );
      Assert.isTrue(
        result.errorMessage.contains('Free start times in'),
        'Other times are offered for ' + wanted
      );
    }
  }

  @IsTest
  static void shouldDescribeInBothZonesAndSaveNothing_WhenTimeIsFree() {
    WL_TestData.configure();
    String bookingKey = WL_TestData.createEnquiries(1)[0];
    WL_CheckMeeting.Result result = checkMeeting(
      bookingKey,
      WL_TestData.FREE_DAY,
      '16:00',
      'Europe/Paris'
    );
    Assert.areEqual(
      'Meeting, Tue 7 Jan 2031, 10:00 to 10:30 (America/New_York time), which is Tue 7 Jan 2031, 16:00 in Europe/Paris',
      result.summary,
      'Both zones are shown'
    );
    Assert.areEqual(codeOf(tenOclock()), result.startCode, 'The exact moment');
    Assert.areEqual(0, countMeetings(), 'A check books nothing');
  }

  // ---- Booking ----

  @IsTest
  static void shouldBookOnThisConversationsLead_WhenConfirmed() {
    WL_TestData.configure();
    WL_TestData.createEnquiry('other@example.com');
    String bookingKey = WL_TestData.createEnquiry('mine@example.com');
    Test.startTest();
    WL_BookMeeting.Result result = book(bookingKey, codeOf(tenOclock()));
    Test.stopTest();
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Event meeting = [
      SELECT WhoId, OwnerId, StartDateTime, EndDateTime
      FROM Event
      WHERE Subject = 'Website meeting: Test van Visitor, Example & Co. (Test)'
    ];
    Assert.areEqual(
      [SELECT Id FROM Lead WHERE Email = 'mine@example.com'].Id,
      meeting.WhoId,
      'The meeting is on the lead from this conversation'
    );
    Assert.areEqual(UserInfo.getUserId(), meeting.OwnerId, 'Calendar owner');
    Assert.areEqual(tenOclock(), meeting.StartDateTime, 'Start');
    Assert.areEqual(tenOclock().addMinutes(30), meeting.EndDateTime, 'End');
  }

  @IsTest
  static void shouldRefuse_WhenTimeWasTakenAfterTheCheck() {
    WL_TestData.configure();
    String bookingKey = WL_TestData.createEnquiries(1)[0];
    String startCode = checkMeeting(
        bookingKey,
        WL_TestData.FREE_DAY,
        '10:00',
        ''
      )
      .startCode;
    WL_TestData.createBusyTime(tenOclock());
    String errorMessage = book(bookingKey, startCode).errorMessage;
    Assert.isTrue(
      errorMessage.startsWith('That time is not available.'),
      'The save checks again: ' + errorMessage
    );
    Assert.isTrue(
      errorMessage.contains('Tue 7 Jan 2031: 09:00, 09:30, 10:30'),
      'Other times on that day are offered: ' + errorMessage
    );
    Assert.areEqual(0, countMeetings(), 'No double booking');
  }

  @IsTest
  static void shouldRefuseSecondMeeting_WhenOneIsBooked() {
    WL_TestData.configure();
    String bookingKey = WL_TestData.createEnquiries(1)[0];
    book(bookingKey, codeOf(tenOclock()));
    Assert.areEqual(
      'A meeting has already been booked in this conversation.',
      book(bookingKey, codeOf(tenOclock().addHours(1))).errorMessage,
      'One meeting per conversation'
    );
    Assert.areEqual(1, countMeetings(), 'Only the first is saved');
  }

  @IsTest
  static void shouldRefuse_WhenBookingKeyIsNotGenuine() {
    WL_TestData.configure();
    WL_TestData.createEnquiry('key@example.com');
    Id leadId = [SELECT Id FROM Lead WHERE Email = 'key@example.com'].Id;
    for (String badKey : new List<String>{ null, '', 'None', leadId, '%' }) {
      Assert.areEqual(
        'Contact details are needed before a meeting can be booked.',
        book(badKey, codeOf(tenOclock())).errorMessage,
        'Booking with key: ' + badKey
      );
      Assert.isFalse(
        findSlots(badKey, '', '').isSuccess,
        'Free times with key: ' + badKey
      );
    }
    Assert.areEqual(0, countMeetings(), 'Nothing is booked');
  }

  @IsTest
  static void shouldRefuse_WhenStartCodeIsInvalid() {
    WL_TestData.configure();
    String bookingKey = WL_TestData.createEnquiries(1)[0];
    Assert.areEqual(
      'Please choose a time first.',
      book(bookingKey, 'tomorrow').errorMessage,
      'Only a checked time can be booked'
    );
  }

  @IsTest
  static void shouldRefuse_WhenDailyLimitIsReached() {
    WL_TestData.configure();
    List<String> bookingKeys = WL_TestData.createEnquiries(2);
    WL_Rules.setting.Max_Meetings_Per_Day__c = 1;
    book(bookingKeys[0], codeOf(tenOclock()));
    Assert.areEqual(
      CLOSED,
      book(bookingKeys[1], codeOf(tenOclock().addHours(1))).errorMessage,
      'The limit is reached'
    );
  }

  @IsTest
  static void shouldBookWithoutName_WhenLeadWasBlocked() {
    WL_TestData.configure();
    String bookingKey = WL_TestData.createEnquiries(1)[0];
    Assert.isTrue(
      book(bookingKey, codeOf(tenOclock())).isSuccess,
      'The visitor cannot tell that the lead was blocked'
    );
    Assert.isNull(
      [SELECT WhoId FROM Event WHERE Subject LIKE 'Website meeting%'].WhoId,
      'Staff find the details on the enquiry'
    );
  }

  @IsTest
  static void shouldBookOnlyOnce_WhenManyWantTheSameTime() {
    WL_TestData.configure();
    List<WL_BookMeeting.Request> requests = new List<WL_BookMeeting.Request>();
    for (String bookingKey : WL_TestData.createEnquiries(BULK_SIZE)) {
      WL_BookMeeting.Request request = new WL_BookMeeting.Request();
      request.bookingKey = bookingKey;
      request.startCode = codeOf(tenOclock());
      requests.add(request);
    }
    Test.startTest();
    List<WL_BookMeeting.Result> results = WL_BookMeeting.execute(requests);
    Test.stopTest();
    Assert.isTrue(results[0].isSuccess, results[0].errorMessage);
    Assert.isTrue(
      results[250].errorMessage.startsWith('That time is not available.'),
      'Everyone else is refused: ' + results[250].errorMessage
    );
    Assert.areEqual(1, countMeetings(), 'One meeting is saved');
  }

  @IsTest
  static void shouldCheckAll_WhenCalledInBulk() {
    WL_TestData.configure();
    List<WL_CheckMeeting.Request> requests = new List<WL_CheckMeeting.Request>();
    for (String bookingKey : WL_TestData.createEnquiries(BULK_SIZE)) {
      requests.add(buildCheck(bookingKey, '2031-01-11', '10:00', ''));
    }
    Test.startTest();
    List<WL_CheckMeeting.Result> results = WL_CheckMeeting.execute(requests);
    Test.stopTest();
    Assert.areEqual(BULK_SIZE, results.size(), 'One result per request');
    Assert.isTrue(
      results[250].errorMessage.startsWith('That is outside meeting hours'),
      results[250].errorMessage
    );
  }

  @IsTest
  static void shouldBookWithoutRecordAccess_WhenUserIsMinimal() {
    User minimalUser = WL_TestData.createMinimalUser();
    WL_TestData.configure();
    System.runAs(minimalUser) {
      String bookingKey = WL_TestData.createEnquiry('minimal@example.com');
      WL_BookMeeting.Result result = book(bookingKey, codeOf(tenOclock()));
      Assert.isTrue(result.isSuccess, result.errorMessage);
      Assert.isFalse(
        Schema.SObjectType.Event.isAccessible() &&
        Schema.SObjectType.Lead.isAccessible(),
        'The user has no access of its own'
      );
    }
    Assert.areEqual(1, countMeetings(), 'The meeting is saved');
  }
}
