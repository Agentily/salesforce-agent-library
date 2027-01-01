/** Settings, stages and text helpers shared by every Recruiting_Coordinator action. */
public with sharing class RC_Rules {
  /** A problem that is safe to show to the user. */
  public class RecruitingException extends Exception {
  }

  public static final String UNAVAILABLE = 'The recruiting data could not be read. Ask your Salesforce administrator to check that you have the Recruiting Coordinator Access permission set.';
  public static final String SETUP_PROBLEM = 'Interviews cannot be arranged, because a value in the Default recruiting setting is wrong. Ask your Salesforce administrator to check it.';
  /** Stages in which an application still waits for something, in order. */
  public static final List<String> OPEN_STAGES = new List<String>{
    'New',
    'In Review',
    'Interview',
    'Offer'
  };
  /** Stages in which an application is finished. */
  public static final List<String> CLOSED_STAGES = new List<String>{
    'Hired',
    'Rejected',
    'Withdrawn'
  };
  public static final String SCHEDULED = 'Scheduled';
  public static final String CANCELLED = 'Cancelled';
  public static final String NEUTRAL_ORDER = 'The order follows dates only. It says nothing about the candidates.';
  private static final Integer DEFAULT_WAITING_DAYS = 7;
  /** Words the model may send when it means an empty value. */
  private static final Set<String> EMPTY_WORDS = new Set<String>{
    'none',
    'null'
  };

  @TestVisible
  private static Datetime fixedNow;

  @TestVisible
  private static RC_Setting__mdt setting {
    get {
      if (setting == null) {
        setting = RC_Setting__mdt.getInstance('Default') ??
          new RC_Setting__mdt();
      }
      return setting;
    }
    set;
  }

  /**
   * Gives the settings. They have no long text, so getInstance() does not cut them.
   * @return The Default setting, or an empty one if it does not exist
   */
  public static RC_Setting__mdt getSetting() {
    return setting;
  }

  /**
   * Gives the current moment. Tests can fix it.
   * @return Now
   */
  public static Datetime getNow() {
    return fixedNow ?? Datetime.now();
  }

  /**
   * Gives the time zone of the interview hours.
   * @return The zone in the setting, or the user's own when it is blank or unknown
   */
  public static TimeZone getZone() {
    TimeZone zone = String.isBlank(setting.Time_Zone__c)
      ? null
      : RC_Clock.findZone(setting.Time_Zone__c);
    return zone ?? UserInfo.getTimeZone();
  }

  /**
   * Gives today's date in the time zone of the interview hours.
   * @return Today
   */
  public static Date getToday() {
    return RC_Clock.toLocalDate(getNow(), getZone());
  }

  /**
   * Gives the limit for waiting too long.
   * @return Days an application may stay in one stage
   */
  public static Integer getWaitingDays() {
    return setting.Waiting_Days__c?.intValue() ?? DEFAULT_WAITING_DAYS;
  }

  /**
   * Cleans text from the model.
   * @param value Any text, or null
   * @return The text on one line without outer spaces. Blank for null, "None" and "null".
   */
  public static String tidy(String value) {
    String text = (value ?? '').normalizeSpace();
    return EMPTY_WORDS.contains(text.toLowerCase()) ? '' : text;
  }

  /**
   * Writes a number of days.
   * @param days The number
   * @return For example "1 day" or "12 days"
   */
  public static String formatDays(Integer days) {
    return days + (days == 1 ? ' day' : ' days');
  }

  /**
   * Writes a date, also when there is none.
   * @param value The date, or null
   * @return For example "Tue 7 Jan 2031", or "not recorded"
   */
  public static String formatDate(Date value) {
    return value == null ? 'not recorded' : RC_Clock.formatDate(value);
  }

  /**
   * Writes an interview time, with its time zone.
   * @param startAt Start
   * @param endAt End
   * @param zoneName Time zone to show it in. The default zone when blank or unknown.
   * @return For example "Tue 7 Jan 2031, 10:00 to 10:45 (Europe/Paris time)"
   */
  public static String formatPeriod(
    Datetime startAt,
    Datetime endAt,
    String zoneName
  ) {
    if (startAt == null || endAt == null) {
      return 'time not recorded';
    }
    TimeZone zone = String.isBlank(zoneName)
      ? null
      : RC_Clock.findZone(zoneName);
    zone = zone ?? getZone();
    return RC_Clock.formatMoment(startAt, zone) +
      ' to ' +
      endAt.format('HH:mm', zone.getID()) +
      ' (' +
      zone.getID() +
      ' time)';
  }
}
