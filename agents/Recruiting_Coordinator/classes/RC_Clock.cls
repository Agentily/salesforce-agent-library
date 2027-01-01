/** Date, time and time zone helpers for Recruiting_Coordinator. */
public with sharing class RC_Clock {
  /** Short day names, Monday first. Always English, whatever the user's language. */
  public static final List<String> WEEKDAYS = new List<String>{
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun'
  };
  private static final List<String> MONTHS = new List<String>{
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  };
  private static final Date A_MONDAY = Date.newInstance(1900, 1, 1);

  /**
   * Reads a date.
   * @param value Text in the form yyyy-MM-dd
   * @return The date
   * @throws RC_Rules.RecruitingException when it is not a real date
   */
  public static Date parseDate(String value) {
    String text = RC_Rules.tidy(value);
    if (Pattern.matches('\\d{4}-\\d{2}-\\d{2}', text)) {
      List<String> parts = text.split('-');
      Integer month = Integer.valueOf(parts[1]);
      Integer day = Integer.valueOf(parts[2]);
      Date parsed = Date.newInstance(Integer.valueOf(parts[0]), month, day);
      // 30 February rolls over to 2 March, so compare the result.
      if (parsed.month() == month && parsed.day() == day) {
        return parsed;
      }
    }
    throw new RC_Rules.RecruitingException(
      'Which date? Give a day, a month and a year.'
    );
  }

  /**
   * Reads a time of day.
   * @param value Text in the form HH:mm
   * @return Minutes after midnight, or null when it is not a time
   */
  public static Integer parseMinutes(String value) {
    String text = RC_Rules.tidy(value);
    if (!Pattern.matches('([01]?\\d|2[0-3]):[0-5]\\d', text)) {
      return null;
    }
    List<String> parts = text.split(':');
    return Integer.valueOf(parts[0]) * 60 + Integer.valueOf(parts[1]);
  }

  /**
   * Finds a time zone.
   * @param value Time zone name, for example Europe/Paris
   * @return The zone, or null when the name is unknown
   */
  public static TimeZone findZone(String value) {
    // An unknown name silently becomes GMT, so compare the result.
    TimeZone found = TimeZone.getTimeZone(value);
    return found.getID().equalsIgnoreCase(value) ? found : null;
  }

  /**
   * Turns a local time into a moment.
   * @param day Local day
   * @param minutes Minutes after local midnight
   * @param zone Time zone of both
   * @return The moment, or null when clocks skip over that local time
   */
  public static Datetime toInstant(Date day, Integer minutes, TimeZone zone) {
    Datetime wallTime = Datetime.newInstanceGmt(
        day,
        Time.newInstance(0, 0, 0, 0)
      )
      .addMinutes(minutes);
    Datetime guess = wallTime.addSeconds(-zone.getOffset(wallTime) / 1000);
    Datetime moment = wallTime.addSeconds(-zone.getOffset(guess) / 1000);
    return moment.format('yyyy-MM-dd HH:mm', zone.getID()) ==
      wallTime.formatGmt('yyyy-MM-dd HH:mm')
      ? moment
      : null;
  }

  /**
   * Finds the local date of a moment.
   * @param moment A moment
   * @param zone Time zone
   * @return The local date there
   */
  public static Date toLocalDate(Datetime moment, TimeZone zone) {
    return Date.valueOf(moment.format('yyyy-MM-dd', zone.getID()));
  }

  /**
   * Names the day of the week.
   * @param day A date
   * @return Its short day name
   */
  public static String getWeekday(Date day) {
    return WEEKDAYS[Math.mod(A_MONDAY.daysBetween(day), 7)];
  }

  /**
   * Formats a date in English.
   * @param day A date
   * @return Text such as Tue 7 Jan 2031
   */
  public static String formatDate(Date day) {
    return getWeekday(day) +
      ' ' +
      day.day() +
      ' ' +
      MONTHS[day.month() - 1] +
      ' ' +
      day.year();
  }

  /**
   * Formats a moment in English.
   * @param moment A moment
   * @param zone Time zone to show it in
   * @return Text such as Tue 7 Jan 2031, 10:00
   */
  public static String formatMoment(Datetime moment, TimeZone zone) {
    return formatDate(toLocalDate(moment, zone)) +
      ', ' +
      moment.format('HH:mm', zone.getID());
  }

  /**
   * Formats a time of day.
   * @param minutes Minutes after midnight
   * @return Text such as 09:00
   */
  public static String formatMinutes(Integer minutes) {
    return String.valueOf(minutes / 60).leftPad(2, '0') +
      ':' +
      String.valueOf(Math.mod(minutes, 60)).leftPad(2, '0');
  }
}
