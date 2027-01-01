/**
 * Free times and meeting rules for Website_Lead_Concierge.
 * A taken time is only ever reported as not available, never why.
 */
public with sharing class WL_Calendar {
  private static final Integer SEARCH_DAYS = 14;
  private static final Integer DAYS_SHOWN = 3;
  private static final Integer MIN_SLOT_MINUTES = 5;
  private static final Integer DEFAULT_DAYS_AHEAD = 30;

  public Id ownerId { get; private set; }
  public Integer slotMinutes { get; private set; }
  private TimeZone calendarZone;
  private Integer openAt;
  private Integer closeAt;
  private Integer noticeHours;
  private Integer maxDaysAhead;
  private Set<String> workingDays = new Set<String>();
  private Map<String, String> freeTextByQuestion = new Map<String, String>();

  /** Read on first use, so a booking can lock the calendar before it. */
  private List<Event> busyTimes {
    get {
      if (busyTimes == null) {
        busyTimes = WL_SystemAccess.getBusyTimes(
          ownerId,
          WL_Rules.getNow().addDays(-1),
          WL_Rules.getNow().addDays(maxDaysAhead + SEARCH_DAYS + 1)
        );
      }
      return busyTimes;
    }
    set;
  }

  /**
   * Loads the calendar settings.
   * @throws WL_Rules.SetupException while meetings are off or a setting is wrong
   */
  public WL_Calendar() {
    WL_Setting__mdt setting = WL_Rules.setting;
    if (String.isBlank(setting.Calendar_Owner__c)) {
      throw new WL_Rules.SetupException(
        'Meetings are off: no Calendar Owner in the Default setting.'
      );
    }
    User owner = WL_SystemAccess.getActiveUser(setting.Calendar_Owner__c);
    if (owner == null) {
      throw new WL_Rules.SetupException(
        'The Calendar Owner is not an active user.'
      );
    }
    ownerId = owner.Id;
    calendarZone = WL_Clock.findZone(
      String.isBlank(setting.Time_Zone__c)
        ? owner.TimeZoneSidKey
        : setting.Time_Zone__c
    );
    openAt = WL_Clock.parseMinutes(setting.Open_Time__c);
    closeAt = WL_Clock.parseMinutes(setting.Close_Time__c);
    slotMinutes = setting.Slot_Minutes__c?.intValue() ?? 0;
    noticeHours = setting.Min_Notice_Hours__c?.intValue() ?? 0;
    maxDaysAhead = setting.Max_Days_Ahead__c?.intValue() ?? DEFAULT_DAYS_AHEAD;
    for (String workingDay : (setting.Working_Days__c ?? '').split(',')) {
      workingDays.add(workingDay.trim().toLowerCase());
    }
    if (
      calendarZone == null ||
      openAt == null ||
      closeAt == null ||
      slotMinutes < MIN_SLOT_MINUTES ||
      openAt + slotMinutes > closeAt
    ) {
      throw new WL_Rules.SetupException(
        'Check the time zone, hours and meeting length in the Default setting.'
      );
    }
  }

  // ---- One time ----

  /**
   * Reads a chosen time and checks that it can be booked.
   * @param day Day the visitor chose, yyyy-MM-dd
   * @param clock Start time the visitor chose, HH:mm
   * @param visitorZone Zone of that day and time, or null for the calendar's
   * @return The start of the meeting
   * @throws WL_Rules.VisitorException when it cannot be booked
   */
  public Datetime parseFreeStart(
    String day,
    String clock,
    TimeZone visitorZone
  ) {
    Date chosenDay = WL_Clock.parseDate(day);
    Integer minutes = WL_Clock.parseMinutes(clock);
    Datetime startAt = minutes == null
      ? null
      : WL_Clock.toInstant(chosenDay, minutes, visitorZone ?? calendarZone);
    if (startAt == null) {
      throw new WL_Rules.VisitorException('That is not a valid time.');
    }
    String problem = findProblem(startAt);
    if (problem != null) {
      throw new WL_Rules.VisitorException(problem);
    }
    return startAt;
  }

  /**
   * Checks whether a time can be booked.
   * @param startAt Start of the meeting
   * @return Why it cannot be booked, or null when it can
   */
  public String findProblem(Datetime startAt) {
    String problem = findRuleProblem(startAt);
    if (problem == null && isBusy(startAt)) {
      problem = 'That time is not available.';
    }
    return problem;
  }

  /**
   * Blocks a time in memory, so a later request in the same batch cannot take it.
   * @param meeting The accepted meeting
   */
  public void addBusy(Event meeting) {
    busyTimes.add(meeting);
    freeTextByQuestion.clear();
  }

  /**
   * Describes a meeting for the visitor.
   * @param startAt Start of the meeting
   * @param visitorZone The visitor's zone, or null when it is the calendar's
   * @return The meeting in the calendar's zone, and in the visitor's when it differs
   */
  public String describe(Datetime startAt, TimeZone visitorZone) {
    return 'Meeting, ' +
      WL_Clock.formatMoment(startAt, calendarZone) +
      ' to ' +
      startAt.addMinutes(slotMinutes).format('HH:mm', calendarZone.getID()) +
      ' (' +
      calendarZone.getID() +
      ' time)' +
      (visitorZone == null
        ? ''
        : ', which is ' +
          WL_Clock.formatMoment(startAt, visitorZone) +
          ' in ' +
          visitorZone.getID());
  }

  /**
   * Reads the time zone the visitor named.
   * @param value Time zone name the visitor gave, or blank
   * @return The visitor's zone, or null when it is blank or the same as the calendar's
   * @throws WL_Rules.VisitorException when the name is unknown
   */
  public TimeZone parseVisitorZone(String value) {
    String zoneName = WL_Rules.tidy(value);
    if (zoneName == '') {
      return null;
    }
    TimeZone visitorZone = WL_Clock.findZone(zoneName);
    if (visitorZone == null) {
      throw new WL_Rules.VisitorException(
        'I did not recognise that time zone. Please name a city, for example Europe/Paris.'
      );
    }
    return visitorZone.getID() == calendarZone.getID() ? null : visitorZone;
  }

  // ---- Free times ----

  /**
   * Lists free times. A blank day finds the next free days.
   * @param day Day to look at, or blank for the next free days
   * @param zoneName The visitor's time zone, or blank for the calendar's
   * @return Today, the coming dates, meeting hours and free start times
   */
  public String listFree(String day, String zoneName) {
    String question = WL_Rules.tidy(day) + '|' + WL_Rules.tidy(zoneName);
    if (!freeTextByQuestion.containsKey(question)) {
      freeTextByQuestion.put(question, buildFreeText(day, zoneName));
    }
    return freeTextByQuestion.get(question);
  }

  /**
   * Lists free times on the day of a time that was refused.
   * @param startAt The refused time
   * @param zoneName The visitor's time zone, or blank for the calendar's
   * @return The same text as listFree
   */
  public String listFreeNear(Datetime startAt, String zoneName) {
    return listFree(
      String.valueOf(WL_Clock.toLocalDate(startAt, calendarZone)),
      zoneName
    );
  }

  private String buildFreeText(String day, String zoneName) {
    Date today = WL_Clock.toLocalDate(WL_Rules.getNow(), calendarZone);
    List<String> dates = new List<String>();
    for (Integer i = 0; i < SEARCH_DAYS; i++) {
      Date nextDay = today.addDays(i);
      dates.add(WL_Clock.formatDate(nextDay) + ' = ' + String.valueOf(nextDay));
    }
    List<String> lines = new List<String>{
      'Today is ' +
      WL_Clock.formatDate(today) +
      '.',
      'Dates: ' + String.join(dates, '; '),
      'Meeting hours: ' +
      describeHours() +
      '.'
    };
    TimeZone visitorZone;
    Date wantedDay;
    try {
      visitorZone = parseVisitorZone(zoneName);
      wantedDay = parseWantedDay(day, today);
    } catch (WL_Rules.VisitorException refusal) {
      lines.add(
        refusal.getMessage() + ' These are the next free times instead.'
      );
    }
    List<String> freeLines = wantedDay == null
      ? new List<String>()
      : findFreeDays(wantedDay, 1, 1, visitorZone);
    if (wantedDay != null && freeLines.isEmpty()) {
      lines.add(
        'Nothing is free on ' +
          WL_Clock.formatDate(wantedDay) +
          '. These are the next free times instead.'
      );
    }
    if (freeLines.isEmpty()) {
      freeLines = findFreeDays(
        wantedDay ?? today,
        SEARCH_DAYS,
        DAYS_SHOWN,
        visitorZone
      );
    }
    lines.add(
      freeLines.isEmpty()
        ? 'No free times in the ' + SEARCH_DAYS + ' days from then.'
        : 'Free start times in ' +
          calendarZone.getID() +
          ' time' +
          (visitorZone == null
            ? ''
            : ', with ' + visitorZone.getID() + ' time in brackets') +
          ':'
    );
    lines.addAll(freeLines);
    return String.join(lines, '\n');
  }

  private Date parseWantedDay(String day, Date today) {
    if (WL_Rules.tidy(day) == '') {
      return null;
    }
    Date wantedDay = WL_Clock.parseDate(day);
    if (wantedDay < today || wantedDay > today.addDays(maxDaysAhead)) {
      throw new WL_Rules.VisitorException(
        'Meetings can be booked from today up to ' +
          maxDaysAhead +
          ' days ahead.'
      );
    }
    return wantedDay;
  }

  private List<String> findFreeDays(
    Date firstDay,
    Integer dayCount,
    Integer daysWanted,
    TimeZone visitorZone
  ) {
    List<String> lines = new List<String>();
    for (Integer i = 0; i < dayCount && lines.size() < daysWanted; i++) {
      Date day = firstDay.addDays(i);
      List<String> times = findFreeTimes(day, visitorZone);
      if (!times.isEmpty()) {
        lines.add(WL_Clock.formatDate(day) + ': ' + String.join(times, ', '));
      }
    }
    return lines;
  }

  private List<String> findFreeTimes(Date day, TimeZone visitorZone) {
    List<String> times = new List<String>();
    if (!isWorkingDay(day)) {
      return times;
    }
    for (
      Integer minutes = openAt;
      minutes + slotMinutes <= closeAt;
      minutes += slotMinutes
    ) {
      Datetime startAt = WL_Clock.toInstant(day, minutes, calendarZone);
      if (
        startAt != null &&
        findNoticeProblem(startAt) == null &&
        !isBusy(startAt)
      ) {
        times.add(
          startAt.format('HH:mm', calendarZone.getID()) +
          (visitorZone == null
            ? ''
            : ' (' + WL_Clock.formatMoment(startAt, visitorZone) + ')')
        );
      }
    }
    return times;
  }

  private String describeHours() {
    List<String> openDays = new List<String>();
    for (String weekday : WL_Clock.WEEKDAYS) {
      if (workingDays.contains(weekday.toLowerCase())) {
        openDays.add(weekday);
      }
    }
    return String.join(openDays, ', ') +
      ', ' +
      WL_Clock.formatMinutes(openAt) +
      ' to ' +
      WL_Clock.formatMinutes(closeAt) +
      ' (' +
      calendarZone.getID() +
      ' time). Meetings last ' +
      slotMinutes +
      ' minutes and need ' +
      noticeHours +
      ' hours notice, up to ' +
      maxDaysAhead +
      ' days ahead';
  }

  // ---- Rules ----

  private Boolean isWorkingDay(Date day) {
    return workingDays.contains(WL_Clock.getWeekday(day).toLowerCase());
  }

  private String findNoticeProblem(Datetime startAt) {
    Datetime rightNow = WL_Rules.getNow();
    if (startAt <= rightNow) {
      return 'That time is in the past.';
    }
    if (startAt < rightNow.addHours(noticeHours)) {
      return 'Meetings need at least ' + noticeHours + ' hours notice.';
    }
    Date lastDay = WL_Clock.toLocalDate(rightNow, calendarZone)
      .addDays(maxDaysAhead);
    if (WL_Clock.toLocalDate(startAt, calendarZone) > lastDay) {
      return 'Meetings can be booked up to ' + maxDaysAhead + ' days ahead.';
    }
    return null;
  }

  private String findRuleProblem(Datetime startAt) {
    String problem = findNoticeProblem(startAt);
    if (problem != null) {
      return problem;
    }
    Integer minutes = WL_Clock.parseMinutes(
      startAt.format('HH:mm', calendarZone.getID())
    );
    if (
      !isWorkingDay(WL_Clock.toLocalDate(startAt, calendarZone)) ||
      minutes < openAt ||
      minutes + slotMinutes > closeAt
    ) {
      return 'That is outside meeting hours: ' + describeHours() + '.';
    }
    if (Math.mod(minutes - openAt, slotMinutes) != 0) {
      return 'Meetings start every ' +
        slotMinutes +
        ' minutes from ' +
        WL_Clock.formatMinutes(openAt) +
        ' (' +
        calendarZone.getID() +
        ' time).';
    }
    return null;
  }

  private Boolean isBusy(Datetime startAt) {
    Datetime endAt = startAt.addMinutes(slotMinutes);
    Date day = WL_Clock.toLocalDate(startAt, calendarZone);
    for (Event busyTime : busyTimes) {
      Boolean blocks = busyTime.IsAllDayEvent
        ? busyTime.ActivityDate <= day && busyTime.EndDateTime.dateGmt() >= day
        : busyTime.StartDateTime < endAt && busyTime.EndDateTime > startAt;
      if (blocks) {
        return true;
      }
    }
    return false;
  }
}
