/**
 * Interview hours and free times. A taken time is only ever reported as not
 * free, never why.
 */
public with sharing class RC_Calendar {
  private static final Integer MIN_MINUTES = 15;
  private static final Integer MAX_MINUTES = 240;
  private static final Integer STEP_MINUTES = 5;
  private static final Integer LISTED_STEP_MINUTES = 30;
  private static final Integer SEARCH_DAYS = 14;
  private static final Integer DAYS_SHOWN = 3;
  private static final Integer DEFAULT_MINUTES = 45;
  private static final Integer DEFAULT_DAYS_AHEAD = 60;

  /** Time that is taken in one calendar. */
  private class Block {
    private Id sourceId;
    private Datetime startAt;
    private Datetime endAt;
    /** Set instead of the times for an all-day event. */
    private Date firstDay;
    private Date lastDay;
  }

  private TimeZone zone;
  private Integer openAt;
  private Integer closeAt;
  private Integer noticeHours;
  private Integer maxDaysAhead;
  private Set<String> workingDays = new Set<String>();
  private Map<Id, List<Block>> blocksByOwner = new Map<Id, List<Block>>();
  private Map<String, String> freeTextByQuestion = new Map<String, String>();

  /**
   * Loads the settings and what is taken in some calendars.
   * @param interviewerIds Calendar owners
   * @throws RC_Rules.RecruitingException when a setting is wrong
   */
  public RC_Calendar(Set<Id> interviewerIds) {
    RC_Setting__mdt setting = RC_Rules.getSetting();
    zone = RC_Rules.getZone();
    openAt = RC_Clock.parseMinutes(setting.Open_Time__c ?? '09:00');
    closeAt = RC_Clock.parseMinutes(setting.Close_Time__c ?? '17:00');
    noticeHours = setting.Min_Notice_Hours__c?.intValue() ?? 0;
    maxDaysAhead = setting.Max_Days_Ahead__c?.intValue() ?? DEFAULT_DAYS_AHEAD;
    for (
      String weekday : (setting.Working_Days__c ?? 'Mon,Tue,Wed,Thu,Fri')
        .split(',')
    ) {
      workingDays.add(weekday.trim().toLowerCase());
    }
    if (
      openAt == null ||
      closeAt == null ||
      openAt >= closeAt ||
      (!String.isBlank(setting.Time_Zone__c) &&
      RC_Clock.findZone(setting.Time_Zone__c) == null)
    ) {
      throw new RC_Rules.RecruitingException(RC_Rules.SETUP_PROBLEM);
    }
    loadBlocks(interviewerIds);
  }

  /**
   * Reads an interview length.
   * @param value Minutes in digits, or blank for the default
   * @return The length in minutes
   * @throws RC_Rules.RecruitingException when it is not a usable length
   */
  public static Integer parseLength(String value) {
    String digits = RC_Rules.tidy(value);
    if (digits == '') {
      return RC_Rules.getSetting().Interview_Minutes__c?.intValue() ??
        DEFAULT_MINUTES;
    }
    Integer minutes = Pattern.matches('\\d{1,4}', digits)
      ? Integer.valueOf(digits)
      : 0;
    if (
      minutes < MIN_MINUTES ||
      minutes > MAX_MINUTES ||
      Math.mod(minutes, STEP_MINUTES) != 0
    ) {
      throw new RC_Rules.RecruitingException(
        'An interview lasts ' +
          MIN_MINUTES +
          ' to ' +
          MAX_MINUTES +
          ' minutes, in steps of ' +
          STEP_MINUTES +
          '.'
      );
    }
    return minutes;
  }

  /**
   * Reads a time zone.
   * @param value Time zone name, or blank
   * @param fallback Zone to use when it is blank
   * @return The zone
   * @throws RC_Rules.RecruitingException when the name is unknown
   */
  public static TimeZone parseZone(String value, TimeZone fallback) {
    String zoneName = RC_Rules.tidy(value);
    if (zoneName == '') {
      return fallback;
    }
    TimeZone found = RC_Clock.findZone(zoneName);
    if (found == null) {
      throw new RC_Rules.RecruitingException(
        'That time zone was not recognised. Name a city, for example Europe/Paris.'
      );
    }
    return found;
  }

  /**
   * Checks whether an interviewer is free and the time follows the rules.
   * @param interviewerId The interviewer
   * @param startAt Start
   * @param minutes Length
   * @param ignoredIds The interview being moved, and its event
   * @return Why the time can't be used, or null when it can
   */
  public String findProblem(
    Id interviewerId,
    Datetime startAt,
    Integer minutes,
    Set<Id> ignoredIds
  ) {
    String problem = findRuleProblem(startAt, minutes);
    if (
      problem == null && isBusy(interviewerId, startAt, minutes, ignoredIds)
    ) {
      problem = 'The interviewer is not free at that time.';
    }
    return problem;
  }

  /**
   * Blocks a time in memory, so that a later request in the same batch can't take it.
   * @param interviewerId The interviewer
   * @param startAt Start
   * @param minutes Length
   */
  public void reserve(Id interviewerId, Datetime startAt, Integer minutes) {
    Block taken = new Block();
    taken.startAt = startAt;
    taken.endAt = startAt.addMinutes(minutes);
    blocksByOwner.get(interviewerId).add(taken);
    freeTextByQuestion.clear();
  }

  /**
   * Describes the rules for interview times.
   * @return Days, hours, time zone, notice and how far ahead
   */
  public String describeHours() {
    List<String> openDays = new List<String>();
    for (String weekday : RC_Clock.WEEKDAYS) {
      if (workingDays.contains(weekday.toLowerCase())) {
        openDays.add(weekday);
      }
    }
    return String.join(openDays, ', ') +
      ', ' +
      RC_Clock.formatMinutes(openAt) +
      ' to ' +
      RC_Clock.formatMinutes(closeAt) +
      ' (' +
      zone.getID() +
      ' time), at least ' +
      noticeHours +
      ' hours ahead and up to ' +
      RC_Rules.formatDays(maxDaysAhead) +
      ' ahead';
  }

  /**
   * Lists times at which an interviewer is free.
   * @param interviewerId The interviewer
   * @param day First day to look at, or null for the next free days
   * @param minutes Length of the interview
   * @param shownZone Time zone to show the times in
   * @return Free start times, every 30 minutes
   */
  public String listFree(
    Id interviewerId,
    Date day,
    Integer minutes,
    TimeZone shownZone
  ) {
    String question = String.join(
      new List<Object>{ interviewerId, day, minutes, shownZone.getID() },
      '|'
    );
    if (!freeTextByQuestion.containsKey(question)) {
      freeTextByQuestion.put(
        question,
        buildFreeText(interviewerId, day, minutes, shownZone)
      );
    }
    return freeTextByQuestion.get(question);
  }

  private String buildFreeText(
    Id interviewerId,
    Date day,
    Integer minutes,
    TimeZone shownZone
  ) {
    Date today = RC_Rules.getToday();
    List<String> lines = day == null
      ? new List<String>()
      : findFreeDays(interviewerId, day, 1, minutes, shownZone);
    String prefix = '';
    if (day != null && lines.isEmpty()) {
      prefix = 'Nothing is free on ' + RC_Clock.formatDate(day) + '. ';
    }
    if (lines.isEmpty()) {
      Date firstDay = day == null || day < today ? today : day;
      lines = findFreeDays(
        interviewerId,
        firstDay,
        SEARCH_DAYS,
        minutes,
        shownZone
      );
    }
    if (lines.isEmpty()) {
      return prefix +
        'No free time was found in the ' +
        SEARCH_DAYS +
        ' days from then.';
    }
    return prefix +
      'Free start times for ' +
      minutes +
      ' minutes (' +
      shownZone.getID() +
      ' time):\n' +
      String.join(lines, '\n');
  }

  private List<String> findFreeDays(
    Id interviewerId,
    Date firstDay,
    Integer dayCount,
    Integer minutes,
    TimeZone shownZone
  ) {
    List<String> lines = new List<String>();
    for (Integer i = 0; i < dayCount && lines.size() < DAYS_SHOWN; i++) {
      Date day = firstDay.addDays(i);
      List<String> times = new List<String>();
      for (
        Integer clock = openAt;
        clock + minutes <= closeAt;
        clock += LISTED_STEP_MINUTES
      ) {
        Datetime startAt = RC_Clock.toInstant(day, clock, zone);
        if (
          startAt != null &&
          findProblem(interviewerId, startAt, minutes, new Set<Id>()) == null
        ) {
          String shown = startAt.format('HH:mm', shownZone.getID());
          Date shownDay = RC_Clock.toLocalDate(startAt, shownZone);
          times.add(
            shownDay == day
              ? shown
              : shown + ' on ' + RC_Clock.formatDate(shownDay)
          );
        }
      }
      if (!times.isEmpty()) {
        lines.add(RC_Clock.formatDate(day) + ': ' + String.join(times, ', '));
      }
    }
    return lines;
  }

  private void loadBlocks(Set<Id> interviewerIds) {
    for (Id interviewerId : interviewerIds) {
      blocksByOwner.put(interviewerId, new List<Block>());
    }
    if (interviewerIds.isEmpty()) {
      return;
    }
    Datetime fromAt = RC_Rules.getNow().addDays(-1);
    Datetime toAt = RC_Rules.getNow().addDays(maxDaysAhead + SEARCH_DAYS + 1);
    for (
      Event entry : RC_SystemAccess.getBusyEvents(interviewerIds, fromAt, toAt)
    ) {
      Block taken = new Block();
      taken.sourceId = entry.Id;
      if (entry.IsAllDayEvent) {
        taken.firstDay = entry.ActivityDate;
        taken.lastDay = entry.EndDateTime.dateGmt();
      } else {
        taken.startAt = entry.StartDateTime;
        taken.endAt = entry.EndDateTime;
      }
      blocksByOwner.get(entry.OwnerId).add(taken);
    }
    for (
      RC_Interview__c item : RC_SystemAccess.getBusyInterviews(
        interviewerIds,
        fromAt,
        toAt
      )
    ) {
      Block taken = new Block();
      taken.sourceId = item.Id;
      taken.startAt = item.Start_Time__c;
      taken.endAt = item.End_Time__c;
      blocksByOwner.get(item.Interviewer__c).add(taken);
    }
  }

  private String findRuleProblem(Datetime startAt, Integer minutes) {
    Datetime rightNow = RC_Rules.getNow();
    if (startAt <= rightNow) {
      return 'That time is in the past.';
    }
    Date day = RC_Clock.toLocalDate(startAt, zone);
    Integer clock = RC_Clock.parseMinutes(
      startAt.format('HH:mm', zone.getID())
    );
    if (
      startAt < rightNow.addHours(noticeHours) ||
      day > RC_Rules.getToday().addDays(maxDaysAhead) ||
      !workingDays.contains(RC_Clock.getWeekday(day).toLowerCase()) ||
      clock < openAt ||
      clock + minutes > closeAt
    ) {
      return 'That time is outside the interview hours: ' +
        describeHours() +
        '.';
    }
    return Math.mod(clock, STEP_MINUTES) == 0
      ? null
      : 'Interviews start on a multiple of ' + STEP_MINUTES + ' minutes.';
  }

  private Boolean isBusy(
    Id interviewerId,
    Datetime startAt,
    Integer minutes,
    Set<Id> ignoredIds
  ) {
    Datetime endAt = startAt.addMinutes(minutes);
    Date day = RC_Clock.toLocalDate(startAt, zone);
    for (Block taken : blocksByOwner.get(interviewerId)) {
      Boolean overlaps = taken.firstDay == null
        ? taken.startAt < endAt && taken.endAt > startAt
        : taken.firstDay <= day && taken.lastDay >= day;
      if (overlaps && !ignoredIds.contains(taken.sourceId)) {
        return true;
      }
    }
    return false;
  }
}
