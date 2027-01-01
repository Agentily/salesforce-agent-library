/**
 * Booking rules shared by the Appointment_Booking actions.
 *
 * `without sharing` + SYSTEM_MODE: the agent user has no access to the calendar.
 * The filters here are the access control, so keep them:
 *  - a customer's appointments: WhoId = the verified contact AND AB_Status__c = 'Booked';
 *  - everything else on the calendar is only ever reported as busy.
 */
public without sharing class AB_Calendar {
  public static final String BOOKED = 'Booked';
  public static final String CANCELLED = 'Cancelled';

  /** Message is safe to show the customer. */
  public class BookingException extends Exception {
  }
  /** Message is for the administrator, never for the customer. */
  public class SetupException extends Exception {
  }

  public class Change {
    public String kind;
    public Id contactId;
    public Event current;
    public String appointmentType;
    public Datetime startAt;
    public Datetime endAt;
    public String summary;
  }

  @TestVisible
  private static AB_Booking_Setting__mdt setting = AB_Booking_Setting__mdt.getInstance(
    'Default'
  );
  @TestVisible
  private static Datetime nowOverride;

  public Id ownerId;
  public TimeZone zone;
  public Integer slotMinutes;
  public Integer maxDaysAhead;
  public List<String> types = new List<String>();
  private Integer openAt;
  private Integer closeAt;
  private Integer noticeHours;
  private Integer maxUpcoming;
  private Set<String> workingDays = new Set<String>();

  public AB_Calendar() {
    if (setting == null || String.isBlank(setting.Calendar_Owner__c)) {
      throw new SetupException(
        'Set the Calendar Owner in the Default setting.'
      );
    }
    List<User> owners = [
      SELECT Id, TimeZoneSidKey
      FROM User
      WHERE Username = :setting.Calendar_Owner__c AND IsActive = TRUE
      WITH SYSTEM_MODE
    ];
    if (owners.isEmpty()) {
      throw new SetupException('The Calendar Owner is not an active user.');
    }
    ownerId = owners[0].Id;
    zone = AB_Dates.findZone(
      String.isBlank(setting.Time_Zone__c)
        ? owners[0].TimeZoneSidKey
        : setting.Time_Zone__c
    );
    openAt = AB_Dates.parseMinutes(setting.Open_Time__c);
    closeAt = AB_Dates.parseMinutes(setting.Close_Time__c);
    slotMinutes = setting.Slot_Minutes__c?.intValue();
    noticeHours = setting.Min_Notice_Hours__c?.intValue() ?? 0;
    maxDaysAhead = setting.Max_Days_Ahead__c?.intValue() ?? 60;
    maxUpcoming = setting.Max_Upcoming__c?.intValue() ?? 3;
    for (String d : (setting.Working_Days__c ?? '').split(',')) {
      workingDays.add(d.trim().toLowerCase());
    }
    for (String t : (setting.Appointment_Types__c ?? '').split(',')) {
      if (String.isNotBlank(t)) {
        types.add(t.trim());
      }
    }
    if (
      zone == null ||
      openAt == null ||
      closeAt == null ||
      slotMinutes == null ||
      slotMinutes < 5 ||
      openAt + slotMinutes > closeAt ||
      types.isEmpty()
    ) {
      throw new SetupException(
        'Check the time zone, hours, length and types in the Default setting.'
      );
    }
  }

  // ---- Customer's own appointments ----

  /** The verified contact's Id, or an error when the value is not a contact Id. */
  public static Id toContactId(String value) {
    if (value instanceof Id) {
      Id result = (Id) value;
      if (result.getSobjectType() == Contact.SObjectType) {
        return result;
      }
    }
    throw new SetupException('No verified contact was passed.');
  }

  public List<Event> upcoming(Id contactId) {
    return [
      SELECT Id, StartDateTime, EndDateTime, AB_Type__c, Subject
      FROM Event
      WHERE
        WhoId = :contactId
        AND OwnerId = :ownerId
        AND AB_Status__c = :BOOKED
        AND IsAllDayEvent = FALSE
        AND StartDateTime > :rightNow()
      WITH SYSTEM_MODE
      ORDER BY StartDateTime
      LIMIT 50
    ];
  }

  // ---- Checking a change ----

  /** Checks a change and throws BookingException with a message for the customer. */
  public Change check(AB_ChangeRequest r) {
    Change c = new Change();
    c.kind = r.changeType;
    c.contactId = toContactId(r.contactId);
    TimeZone theirs = customerZone(r.timeZone);
    List<Event> mine = upcoming(c.contactId);
    if (c.kind != 'book') {
      for (Event e : mine) {
        if (code(e.StartDateTime) == AB_Dates.clean(r.currentStart)) {
          c.current = e;
        }
      }
      if (c.current == null) {
        throw new BookingException(
          'You have no upcoming appointment at that time.'
        );
      }
      c.appointmentType = c.current.AB_Type__c;
    }
    if (c.kind == 'find' || c.kind == 'cancel') {
      c.summary = describe(
        c.appointmentType,
        c.current.StartDateTime,
        c.current.EndDateTime,
        theirs
      );
      return c;
    }
    if (c.kind != 'book' && c.kind != 'move') {
      throw new SetupException('Unknown change type: ' + c.kind);
    }
    if (c.kind == 'book') {
      c.appointmentType = matchType(r.appointmentType);
    }
    c.startAt = parseStart(r.newDate, r.newTime, theirs ?? zone);
    c.endAt = c.startAt.addMinutes(slotMinutes);
    for (Event e : mine) {
      if (e.StartDateTime == c.startAt) {
        throw new BookingException(
          'You already have an appointment at that time.'
        );
      }
    }
    if (c.kind == 'book' && mine.size() >= maxUpcoming) {
      throw new BookingException(
        'You already have ' +
          mine.size() +
          ' upcoming appointments, which is the most we can book online.'
      );
    }
    checkOpen(c.startAt);
    if (
      isBusy(busyBetween(c.startAt, c.endAt, c.current?.Id), c.startAt, c.endAt)
    ) {
      throw new BookingException(
        'That time is not available. Please choose another.'
      );
    }
    c.summary = describe(c.appointmentType, c.startAt, c.endAt, theirs);
    if (c.kind == 'move') {
      c.summary =
        'From: ' +
        describe(
          c.appointmentType,
          c.current.StartDateTime,
          c.current.EndDateTime,
          theirs
        ) +
        '\nTo: ' +
        c.summary;
    }
    return c;
  }

  /**
   * Makes other bookings on this calendar wait until this transaction ends.
   * Call it before check(), so the check sees every booking already saved.
   */
  public void lock() {
    Database.upsert(
      new AB_Calendar_Lock__c(Calendar_Key__c = ownerId),
      AB_Calendar_Lock__c.Calendar_Key__c,
      AccessLevel.SYSTEM_MODE
    );
  }

  // ---- Free times ----

  /** Free start times by day, from `first` until `wanted` days with free times are found. */
  public List<String> freeTimes(
    Date first,
    Integer days,
    Integer wanted,
    TimeZone theirs
  ) {
    List<String> lines = new List<String>();
    Datetime fromAt = instant(first, 0);
    Datetime toAt = instant(first.addDays(days), 0);
    List<Event> busy = busyBetween(fromAt, toAt, null);
    Integer found = 0;
    for (Integer i = 0; i < days && found < wanted; i++) {
      Date day = first.addDays(i);
      List<String> times = new List<String>();
      if (isWorkingDay(day)) {
        for (Integer m = openAt; m + slotMinutes <= closeAt; m += slotMinutes) {
          Datetime s = instant(day, m);
          if (
            s != null &&
            timeProblem(s) == null &&
            !isBusy(busy, s, s.addMinutes(slotMinutes))
          ) {
            times.add(
              s.format('HH:mm', zone.getID()) +
              (theirs == null
                ? ''
                : ' (' +
                  AB_Dates.pretty(s, theirs) +
                  ' ' +
                  theirs.getID() +
                  ')')
            );
          }
        }
      }
      if (!times.isEmpty()) {
        found++;
        lines.add(AB_Dates.prettyDate(day) + ': ' + String.join(times, ', '));
      }
    }
    return lines;
  }

  public String hours() {
    List<String> open = new List<String>();
    for (String d : AB_Dates.WEEKDAYS) {
      if (workingDays.contains(d.toLowerCase())) {
        open.add(d);
      }
    }
    return String.join(open, ', ') +
      ', ' +
      setting.Open_Time__c +
      ' to ' +
      setting.Close_Time__c +
      ' (' +
      zone.getID() +
      ' time). Appointments last ' +
      slotMinutes +
      ' minutes and need ' +
      noticeHours +
      ' hours notice, up to ' +
      maxDaysAhead +
      ' days ahead';
  }

  /** Today's date in the calendar's zone. */
  public Date today() {
    return localDate(rightNow());
  }

  // ---- Dates and time zones ----

  /** The current moment. Tests can set it. */
  public static Datetime rightNow() {
    return nowOverride ?? Datetime.now();
  }

  /** The customer's zone, or null when it is blank or the same as the calendar's. */
  public TimeZone customerZone(String value) {
    String v = AB_Dates.clean(value);
    if (v == '') {
      return null;
    }
    TimeZone z = AB_Dates.findZone(v);
    if (z == null) {
      throw new BookingException(
        'I did not recognise that time zone. Please name a city, for example Europe/Paris.'
      );
    }
    return z.getID() == zone.getID() ? null : z;
  }

  /** Start time as yyyy-MM-dd HH:mm in the calendar's zone. Used to pick an appointment. */
  public String code(Datetime value) {
    return value.format('yyyy-MM-dd HH:mm', zone.getID());
  }

  public String describe(
    String appointmentType,
    Datetime startAt,
    Datetime endAt,
    TimeZone theirs
  ) {
    String text =
      (appointmentType ?? 'Appointment') +
      ', ' +
      AB_Dates.pretty(startAt, zone) +
      ' to ' +
      endAt.format('HH:mm', zone.getID()) +
      ' (' +
      zone.getID() +
      ' time)';
    return theirs == null
      ? text
      : text +
        ', which is ' +
        AB_Dates.pretty(startAt, theirs) +
        ' in ' +
        theirs.getID();
  }

  private Date localDate(Datetime value) {
    return Date.valueOf(value.format('yyyy-MM-dd', zone.getID()));
  }

  private Datetime parseStart(String day, String clock, TimeZone z) {
    Date d = AB_Dates.parseDate(day);
    Integer m = AB_Dates.parseMinutes(clock);
    Datetime result = m == null ? null : AB_Dates.toInstant(d, m, z);
    if (result == null) {
      throw new BookingException('That is not a valid time.');
    }
    return result;
  }

  private Datetime instant(Date d, Integer minutes) {
    return AB_Dates.toInstant(d, minutes, zone);
  }

  // ---- Rules ----

  private String matchType(String value) {
    for (String t : types) {
      if (t.equalsIgnoreCase(AB_Dates.clean(value))) {
        return t;
      }
    }
    throw new BookingException(
      'Please choose an appointment type: ' + String.join(types, ', ') + '.'
    );
  }

  private Boolean isWorkingDay(Date d) {
    return workingDays.contains(AB_Dates.weekday(d).toLowerCase());
  }

  private String timeProblem(Datetime startAt) {
    if (startAt <= rightNow()) {
      return 'That time is in the past.';
    }
    if (startAt < rightNow().addHours(noticeHours)) {
      return 'Appointments need at least ' + noticeHours + ' hours notice.';
    }
    if (localDate(startAt) > today().addDays(maxDaysAhead)) {
      return 'Appointments can be booked up to ' +
        maxDaysAhead +
        ' days ahead.';
    }
    return null;
  }

  private void checkOpen(Datetime startAt) {
    String problem = timeProblem(startAt);
    Integer m = AB_Dates.parseMinutes(startAt.format('HH:mm', zone.getID()));
    if (
      problem == null &&
      (!isWorkingDay(localDate(startAt)) ||
      m < openAt ||
      m + slotMinutes > closeAt)
    ) {
      problem = 'That is outside our opening hours: ' + hours() + '.';
    }
    if (problem == null && Math.mod(m - openAt, slotMinutes) != 0) {
      problem =
        'Appointments start every ' +
        slotMinutes +
        ' minutes from ' +
        setting.Open_Time__c +
        '.';
    }
    if (problem != null) {
      throw new BookingException(problem);
    }
  }

  /** Everything that blocks time, whoever it is with. Never show these to a customer. */
  private List<Event> busyBetween(Datetime fromAt, Datetime toAt, Id ignoreId) {
    Date firstDay = localDate(fromAt);
    Date lastDay = localDate(toAt);
    // All-day events are stored as midnight GMT of their first and last day.
    Datetime firstMidnight = Datetime.newInstanceGmt(
      firstDay,
      Time.newInstance(0, 0, 0, 0)
    );
    return [
      SELECT Id, IsAllDayEvent, ActivityDate, StartDateTime, EndDateTime
      FROM Event
      WHERE
        OwnerId = :ownerId
        AND Id != :ignoreId
        AND IsRecurrence = FALSE
        AND ShowAs != 'Free'
        AND ((IsAllDayEvent = FALSE
        AND StartDateTime < :toAt
        AND EndDateTime > :fromAt)
        OR (IsAllDayEvent = TRUE
        AND ActivityDate <= :lastDay
        AND EndDateTime >= :firstMidnight))
      WITH SYSTEM_MODE
    ];
  }

  private Boolean isBusy(List<Event> busy, Datetime startAt, Datetime endAt) {
    for (Event e : busy) {
      if (e.IsAllDayEvent) {
        Date d = localDate(startAt);
        if (e.ActivityDate <= d && e.EndDateTime.dateGmt() >= d) {
          return true;
        }
      } else if (e.StartDateTime < endAt && e.EndDateTime > startAt) {
        return true;
      }
    }
    return false;
  }
}
