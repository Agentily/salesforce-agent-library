/** Tests for the Appointment_Booking actions. */
@IsTest
private class AB_BookingTest {
  private static final String ZONE = 'America/New_York';

  /** A Monday, 08:00 in New York. */
  private static Datetime monday() {
    return Datetime.newInstanceGmt(2027, 1, 4, 13, 0, 0);
  }

  private static void configure() {
    AB_Calendar.setting = new AB_Booking_Setting__mdt(
      Calendar_Owner__c = UserInfo.getUserName(),
      Time_Zone__c = ZONE,
      Open_Time__c = '09:00',
      Close_Time__c = '17:00',
      Working_Days__c = 'Mon,Tue,Wed,Thu,Fri',
      Appointment_Types__c = 'Consultation, Phone call',
      Slot_Minutes__c = 30,
      Min_Notice_Hours__c = 2,
      Max_Days_Ahead__c = 90,
      Max_Upcoming__c = 2
    );
    AB_Calendar.nowOverride = monday();
  }

  private static Contact customer(String lastName) {
    Contact c = new Contact(LastName = lastName);
    insert c;
    return c;
  }

  private static AB_ChangeRequest request(Id contactId, String kind) {
    AB_ChangeRequest r = new AB_ChangeRequest();
    r.contactId = contactId;
    r.changeType = kind;
    r.appointmentType = 'consultation';
    return r;
  }

  private static AB_ChangeRequest book(Id contactId, String day, String clock) {
    AB_ChangeRequest r = request(contactId, 'book');
    r.newDate = day;
    r.newTime = clock;
    return r;
  }

  private static AB_ChangeResult check(AB_ChangeRequest r) {
    return AB_CheckChange.execute(new List<AB_ChangeRequest>{ r })[0];
  }

  private static AB_ChangeResult save(AB_ChangeRequest r) {
    return AB_SaveChange.execute(new List<AB_ChangeRequest>{ r })[0];
  }

  private static AB_ListAppointments.Result mine(Id contactId) {
    AB_ListAppointments.Request r = new AB_ListAppointments.Request();
    r.contactId = contactId;
    return AB_ListAppointments.execute(
      new List<AB_ListAppointments.Request>{ r }
    )[0];
  }

  private static AB_FindSlots.Result slots(String day, String zone) {
    AB_FindSlots.Request r = new AB_FindSlots.Request();
    r.day = day;
    r.timeZone = zone;
    return AB_FindSlots.execute(new List<AB_FindSlots.Request>{ r })[0];
  }

  private static void assertRefused(AB_ChangeRequest r, String expected) {
    for (AB_ChangeResult res : new List<AB_ChangeResult>{ check(r), save(r) }) {
      Assert.isFalse(res.isSuccess, res.message);
      Assert.isTrue(res.message.contains(expected), res.message);
    }
  }

  @IsTest
  static void bookingIsCheckedThenSaved() {
    configure();
    Contact c = customer('Tester');
    AB_ChangeRequest r = book(c.Id, '2027-01-05', '10:00');

    AB_ChangeResult checked = check(r);
    Assert.isTrue(checked.isSuccess, checked.message);
    Assert.areEqual(0, [SELECT COUNT() FROM Event], 'A check saves nothing');

    AB_ChangeResult saved = save(r);
    Assert.isTrue(saved.isSuccess, saved.message);
    Assert.areEqual(
      'Consultation, Tue 5 Jan 2027, 10:00 to 10:30 (America/New_York time)',
      saved.message
    );
    Event e = [
      SELECT WhoId, OwnerId, StartDateTime, EndDateTime, AB_Status__c, ShowAs
      FROM Event
    ];
    Assert.areEqual(c.Id, e.WhoId);
    Assert.areEqual(UserInfo.getUserId(), e.OwnerId);
    Assert.areEqual(
      Datetime.newInstanceGmt(2027, 1, 5, 15, 0, 0),
      e.StartDateTime
    );
    Assert.areEqual(e.StartDateTime.addMinutes(30), e.EndDateTime);
    Assert.areEqual('Booked', e.AB_Status__c);
    Assert.areEqual('Busy', e.ShowAs);
  }

  @IsTest
  static void timeTakenAfterTheCheckIsNotBookedTwice() {
    configure();
    AB_ChangeRequest first = book(customer('One').Id, '2027-01-05', '10:00');
    AB_ChangeRequest second = book(customer('Two').Id, '2027-01-05', '10:00');
    Assert.isTrue(check(first).isSuccess);
    Assert.isTrue(check(second).isSuccess);

    List<AB_ChangeResult> res = AB_SaveChange.execute(
      new List<AB_ChangeRequest>{ first, second }
    );
    Assert.isTrue(res[0].isSuccess, res[0].message);
    Assert.isFalse(res[1].isSuccess, 'The same time must not be booked twice');
    Assert.isTrue(res[1].message.contains('not available'), res[1].message);
    Assert.areEqual(1, [SELECT COUNT() FROM Event]);
  }

  @IsTest
  static void moveChangesOnlyTheTime() {
    configure();
    Contact c = customer('Tester');
    save(book(c.Id, '2027-01-05', '10:00'));
    AB_ChangeRequest r = request(c.Id, 'move');
    r.currentStart = '2027-01-05 10:00';
    r.newDate = '2027-01-06';
    r.newTime = '14:30';
    AB_ChangeResult res = save(r);
    Assert.isTrue(res.isSuccess, res.message);
    Event e = [SELECT StartDateTime, AB_Type__c FROM Event];
    Assert.areEqual(
      Datetime.newInstanceGmt(2027, 1, 6, 19, 30, 0),
      e.StartDateTime
    );
    Assert.areEqual('Consultation', e.AB_Type__c);
  }

  @IsTest
  static void cancelFreesTheTimeAndKeepsTheRecord() {
    configure();
    Contact c = customer('Tester');
    save(book(c.Id, '2027-01-05', '10:00'));
    AB_ChangeRequest r = request(c.Id, 'cancel');
    r.currentStart = '2027-01-05 10:00';
    Assert.isTrue(save(r).isSuccess);
    Assert.areEqual('Cancelled', [SELECT AB_Status__c FROM Event].AB_Status__c);
    Assert.areEqual('0', mine(c.Id).matchCount);
    Assert.isTrue(save(book(c.Id, '2027-01-05', '10:00')).isSuccess);
  }

  @IsTest
  static void anotherCustomersAppointmentIsNeitherShownNorChanged() {
    configure();
    Contact other = customer('Other');
    Contact me = customer('Tester');
    save(book(other.Id, '2027-01-05', '10:00'));

    Assert.areEqual('0', mine(me.Id).matchCount);
    Assert.areEqual('1', mine(other.Id).matchCount);
    for (String kind : new List<String>{ 'move', 'cancel' }) {
      AB_ChangeRequest r = request(me.Id, kind);
      r.currentStart = '2027-01-05 10:00';
      r.newDate = '2027-01-06';
      r.newTime = '10:00';
      assertRefused(r, 'no upcoming appointment');
    }
    String free = slots('2027-01-05', '').slotsSummary;
    Assert.isFalse(free.contains('10:00'), free);
    Assert.isFalse(free.contains('Other'), free);
  }

  @IsTest
  static void staffEventsBlockTimeButAreNotShown() {
    configure();
    Contact c = customer('Tester');
    Datetime ten = Datetime.newInstanceGmt(2027, 1, 5, 15, 0, 0);
    insert new List<Event>{
      new Event(
        Subject = 'Private review',
        WhoId = c.Id,
        StartDateTime = ten.addMinutes(-15),
        EndDateTime = ten.addMinutes(15)
      ),
      new Event(
        Subject = 'Holiday',
        IsAllDayEvent = true,
        StartDateTime = Datetime.newInstanceGmt(2027, 1, 6, 0, 0, 0),
        EndDateTime = Datetime.newInstanceGmt(2027, 1, 7, 0, 0, 0)
      ),
      new Event(
        Subject = 'Reminder',
        ShowAs = 'Free',
        StartDateTime = ten.addHours(2),
        EndDateTime = ten.addHours(3)
      )
    };
    Assert.areEqual('0', mine(c.Id).matchCount, 'Only bookings are shown');
    assertRefused(book(c.Id, '2027-01-05', '10:00'), 'not available');
    assertRefused(book(c.Id, '2027-01-05', '09:30'), 'not available');
    assertRefused(book(c.Id, '2027-01-06', '09:00'), 'not available');
    assertRefused(book(c.Id, '2027-01-07', '16:30'), 'not available');
    Assert.isTrue(check(book(c.Id, '2027-01-05', '10:30')).isSuccess);
    Assert.isTrue(check(book(c.Id, '2027-01-05', '12:00')).isSuccess);
    Assert.isTrue(check(book(c.Id, '2027-01-08', '09:00')).isSuccess);
    String free = slots('2027-01-06', '').slotsSummary;
    Assert.isTrue(free.contains('Nothing is free on Wed 6 Jan 2027'), free);
    Assert.isTrue(free.contains('Fri 8 Jan 2027: 09:00'), free);
    Assert.isFalse(free.contains('Holiday'), free);
  }

  @IsTest
  static void invalidTimesAreRefused() {
    configure();
    Id c = customer('Tester').Id;
    assertRefused(book(c, '2027-01-03', '10:00'), 'in the past');
    assertRefused(book(c, '2027-01-04', '09:30'), 'notice');
    assertRefused(book(c, '2027-01-09', '10:00'), 'opening hours');
    assertRefused(book(c, '2027-01-05', '17:00'), 'opening hours');
    assertRefused(book(c, '2027-01-05', '10:10'), 'every 30 minutes');
    assertRefused(book(c, '2027-06-01', '10:00'), 'days ahead');
    assertRefused(book(c, '2027-02-30', '10:00'), 'valid date');
    assertRefused(book(c, 'tomorrow', '10:00'), 'valid date');
    assertRefused(book(c, '2027-01-05', '25:00'), 'valid time');
    AB_ChangeRequest r = book(c, '2027-01-05', '10:00');
    r.appointmentType = 'Haircut';
    assertRefused(r, 'Consultation, Phone call');
  }

  @IsTest
  static void timeZonesAndClockChangesAreHandled() {
    configure();
    Id c = customer('Tester').Id;
    AB_ChangeRequest r = book(c, '2027-01-05', '16:00');
    r.timeZone = 'Europe/London';
    AB_ChangeResult res = check(r);
    Assert.isTrue(res.isSuccess, res.message);
    Assert.isTrue(res.message.contains('11:00 to 11:30'), res.message);
    Assert.isTrue(res.message.contains('16:00 in Europe/London'), res.message);
    r.timeZone = 'Nowhere/City';
    assertRefused(r, 'time zone');

    // New York moves to summer time on 14 March 2027, so 09:00 is 13:00 GMT.
    Assert.isTrue(save(book(c, '2027-03-15', '09:00')).isSuccess);
    Assert.areEqual(
      Datetime.newInstanceGmt(2027, 3, 15, 13, 0, 0),
      [SELECT StartDateTime FROM Event].StartDateTime
    );
    // 02:30 does not exist that night.
    assertRefused(book(c, '2027-03-14', '02:30'), 'valid time');

    String free = slots('2027-01-05', 'Asia/Kolkata').slotsSummary;
    Assert.isTrue(
      free.contains('09:00 (Tue 5 Jan 2027, 19:30 Asia/Kolkata)'),
      free
    );
  }

  @IsTest
  static void customerLimitsApply() {
    configure();
    Id c = customer('Tester').Id;
    Assert.isTrue(save(book(c, '2027-01-05', '10:00')).isSuccess);
    assertRefused(
      book(c, '2027-01-05', '10:00'),
      'already have an appointment'
    );
    Assert.isTrue(save(book(c, '2027-01-05', '11:00')).isSuccess);
    assertRefused(book(c, '2027-01-05', '12:00'), 'most we can book');
  }

  @IsTest
  static void freeTimesStartWithTheNextOpenDays() {
    configure();
    String free = slots('', '').slotsSummary;
    Assert.isTrue(free.contains('Today is Mon 4 Jan 2027'), free);
    Assert.isTrue(free.contains('Mon 4 Jan 2027: 10:00'), free);
    Assert.isTrue(
      slots('2026-12-01', '').slotsSummary.contains('in the past'),
      'A past day is explained'
    );
    Assert.isTrue(
      slots('2027-12-01', '').slotsSummary.contains('up to 90 days ahead'),
      'A day too far ahead is explained'
    );
  }

  @IsTest
  static void failuresAreSafeForTheCustomer() {
    configure();
    Contact c = customer('Tester');
    AB_ChangeRequest noContact = book(null, '2027-01-05', '10:00');
    Assert.isFalse(check(noContact).isSuccess);
    Assert.isFalse(save(noContact).isSuccess);
    Assert.isFalse(save(request(c.Id, 'other')).isSuccess);
    Assert.isFalse(mine(UserInfo.getUserId()).isSuccess);

    AB_ChangeRequest find = request(c.Id, 'find');
    save(book(c.Id, '2027-01-05', '10:00'));
    find.currentStart = '2027-01-05 10:00';
    Assert.isTrue(check(find).isSuccess);
    Assert.isFalse(save(find).isSuccess, 'find never saves');

    for (String owner : new List<String>{ '', 'nobody@example.com' }) {
      AB_Calendar.setting.Calendar_Owner__c = owner;
      Assert.isFalse(slots('', '').isSuccess);
      AB_ChangeResult res = check(book(c.Id, '2027-01-05', '11:00'));
      Assert.isFalse(res.isSuccess);
      Assert.isTrue(res.message.contains('not available right now'));
    }
    configure();
    AB_Calendar.setting.Open_Time__c = 'nine';
    Assert.isFalse(slots('', '').isSuccess);
  }
}
