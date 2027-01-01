/**
 * Date and time zone helpers for the Appointment_Booking actions.
 * They read and write no records.
 */
public with sharing class AB_Dates {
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

  /** A yyyy-MM-dd date. Throws BookingException when it is not a real date. */
  public static Date parseDate(String value) {
    String v = clean(value);
    // Date.valueOf rolls 30 February over to 2 March, so compare the result.
    if (Pattern.matches('\\d{4}-\\d{2}-\\d{2}', v)) {
      List<String> p = v.split('-');
      Integer month = Integer.valueOf(p[1]);
      Integer day = Integer.valueOf(p[2]);
      Date d = Date.newInstance(Integer.valueOf(p[0]), month, day);
      if (d.month() == month && d.day() == day) {
        return d;
      }
    }
    throw new AB_Calendar.BookingException('That is not a valid date.');
  }

  /** English day and month names, whatever the language of the running user. */
  public static String prettyDate(Date d) {
    return weekday(d) +
      ' ' +
      d.day() +
      ' ' +
      MONTHS[d.month() - 1] +
      ' ' +
      d.year();
  }

  /** Day, date and time in the given zone. */
  public static String pretty(Datetime value, TimeZone z) {
    return prettyDate(Date.valueOf(value.format('yyyy-MM-dd', z.getID()))) +
      ', ' +
      value.format('HH:mm', z.getID());
  }

  /** Short English day name, such as Mon. */
  public static String weekday(Date d) {
    // 1 January 1900 was a Monday.
    return WEEKDAYS[Math.mod(Date.newInstance(1900, 1, 1).daysBetween(d), 7)];
  }

  /** The named time zone, or null when the name is unknown. */
  public static TimeZone findZone(String value) {
    // An unknown name silently becomes GMT, so compare the result.
    TimeZone z = TimeZone.getTimeZone(value);
    return z.getID().equalsIgnoreCase(value) ? z : null;
  }

  /** Trimmed text. Blank, "none" and "null" all become blank. */
  public static String clean(String value) {
    String v = value?.trim() ?? '';
    return v.equalsIgnoreCase('none') || v.equalsIgnoreCase('null') ? '' : v;
  }

  /** Minutes after midnight for HH:mm, or null when it is not a time. */
  public static Integer parseMinutes(String value) {
    String v = clean(value);
    if (!Pattern.matches('([01]?\\d|2[0-3]):[0-5]\\d', v)) {
      return null;
    }
    List<String> p = v.split(':');
    return Integer.valueOf(p[0]) * 60 + Integer.valueOf(p[1]);
  }

  /** Local time to a moment in time. Null when clocks skip over that local time. */
  public static Datetime toInstant(Date d, Integer minutes, TimeZone z) {
    Datetime wall = Datetime.newInstanceGmt(d, Time.newInstance(0, 0, 0, 0))
      .addMinutes(minutes);
    Datetime guess = wall.addSeconds(-z.getOffset(wall) / 1000);
    Datetime result = wall.addSeconds(-z.getOffset(guess) / 1000);
    // At midnight some zones skip the hour; a day boundary may then start later.
    if (
      minutes > 0 &&
      result.format('yyyy-MM-dd HH:mm', z.getID()) !=
      wall.formatGmt('yyyy-MM-dd HH:mm')
    ) {
      return null;
    }
    return result;
  }
}
