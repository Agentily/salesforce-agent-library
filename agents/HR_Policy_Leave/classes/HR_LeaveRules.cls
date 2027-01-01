/** Leave request rules shared by HR_LeaveOptions, HR_CheckLeave and HR_SubmitLeave. */
public with sharing class HR_LeaveRules {
  /** Leave types employees can request here. Edit to match your policy. */
  public static final List<String> LEAVE_TYPES = new List<String>{
    'Annual leave',
    'Personal leave',
    'Unpaid leave'
  };
  public static final Integer MAX_DAYS = 60;
  public static final Integer MAX_DAYS_AHEAD = 365;

  public class LeaveException extends Exception {
  }

  /** A request that passed every check. */
  public class Leave {
    public String leaveType;
    public Date startDate;
    public Date endDate;
    public Integer weekdays;

    public String summary() {
      return leaveType +
        ', ' +
        (startDate == endDate
          ? pretty(startDate)
          : pretty(startDate) + ' to ' + pretty(endDate)) +
        ' (' +
        weekdays +
        (weekdays == 1 ? ' weekday' : ' weekdays') +
        ', public holidays not deducted)';
    }
  }

  /** Checks a request and throws LeaveException with a message for the employee. */
  public static Leave check(
    String leaveType,
    String startText,
    String endText
  ) {
    Leave l = new Leave();
    l.leaveType = matchType(leaveType);
    l.startDate = parse(startText, 'first');
    l.endDate = parse(endText, 'last');
    if (l.startDate < Date.today()) {
      throw new LeaveException('The first day of leave is in the past.');
    }
    if (l.endDate < l.startDate) {
      throw new LeaveException('The last day is before the first day.');
    }
    if (l.startDate > Date.today().addDays(MAX_DAYS_AHEAD)) {
      throw new LeaveException(
        'Leave can be requested up to ' + MAX_DAYS_AHEAD + ' days ahead.'
      );
    }
    if (l.startDate.daysBetween(l.endDate) >= MAX_DAYS) {
      throw new LeaveException(
        'One request can cover up to ' +
          MAX_DAYS +
          ' days. Please speak to HR about longer leave.'
      );
    }
    l.weekdays = countWeekdays(l.startDate, l.endDate);
    if (l.weekdays == 0) {
      throw new LeaveException('Those dates contain only weekend days.');
    }
    return l;
  }

  /** Date for the employee, such as Mon 5 Jan 2026. */
  public static String pretty(Date d) {
    return Datetime.newInstance(d, Time.newInstance(12, 0, 0, 0))
      .format('EEE d MMM yyyy');
  }

  /** Date as yyyy-MM-dd. */
  public static String iso(Date d) {
    return Datetime.newInstance(d, Time.newInstance(12, 0, 0, 0))
      .format('yyyy-MM-dd');
  }

  private static String matchType(String leaveType) {
    for (String t : LEAVE_TYPES) {
      if (t.equalsIgnoreCase(leaveType?.trim())) {
        return t;
      }
    }
    throw new LeaveException(
      'That type of leave cannot be logged here. Choose one of: ' +
        String.join(LEAVE_TYPES, ', ') +
        '. For anything else, please speak to HR.'
    );
  }

  private static Date parse(String value, String which) {
    String v = value?.trim();
    // Date.valueOf rolls impossible dates over (30 February becomes 2 March),
    // so the result must match the text exactly.
    if (v != null && Pattern.matches('\\d{4}-\\d{2}-\\d{2}', v)) {
      try {
        Date d = Date.valueOf(v);
        if (iso(d) == v) {
          return d;
        }
      } catch (TypeException e) {
        System.debug(LoggingLevel.FINE, 'Not a date: ' + e.getMessage());
      }
    }
    throw new LeaveException(
      'The ' + which + ' day of leave is not a valid date.'
    );
  }

  private static Integer countWeekdays(Date startDate, Date endDate) {
    // A Monday, so 0 to 4 are weekdays.
    Date monday = Date.newInstance(1900, 1, 1);
    Integer total = 0;
    for (Date d = startDate; d <= endDate; d = d.addDays(1)) {
      if (Math.mod(monday.daysBetween(d), 7) < 5) {
        total++;
      }
    }
    return total;
  }
}
