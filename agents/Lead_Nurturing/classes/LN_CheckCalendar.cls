/** Backs Lead_Nurturing action check_calendar: target "apex://LN_CheckCalendar" */
public with sharing class LN_CheckCalendar {
  private static final Integer FIRST_HOUR = 9;
  private static final Integer LAST_HOUR = 17;
  private static final Integer MAX_SLOTS = 5;

  public class Request {
    @InvocableVariable(
      label='From Date'
      description='First date to check, yyyy-MM-dd. Defaults to tomorrow.'
    )
    public String fromDate;
  }
  public class Result {
    @InvocableVariable(
      label='Availability'
      description='Free 30-minute slots, each with the value to pass when booking'
    )
    public String availability;
    @InvocableVariable(
      label='Is Success'
      description='Whether the calendar was checked'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if the check failed'
    )
    public String errorMessage;
  }

  /**
   * Find free 30-minute weekday slots on the running user calendar over 5 days.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Check Calendar'
    description='Find free 30-minute weekday slots on the running user calendar over 5 days'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      try {
        Date start = String.isBlank(r.fromDate)
          ? Date.today().addDays(1)
          : Date.valueOf(r.fromDate.trim());
        if (start < Date.today()) {
          start = Date.today();
        }
        res.availability = findSlots(start);
        res.isSuccess = true;
      } catch (Exception e) {
        res.isSuccess = false;
        res.errorMessage = 'Could not check the calendar: ' + safeMessage(e);
      }
      out.add(res);
    }
    return out;
  }

  private static String findSlots(Date start) {
    Datetime windowStart = Datetime.newInstance(
      start,
      Time.newInstance(0, 0, 0, 0)
    );
    Datetime windowEnd = windowStart.addDays(5);
    Date startDay = start;
    Date endDay = start.addDays(5);
    List<Event> busy = [
      SELECT StartDateTime, EndDateTime, IsAllDayEvent, ActivityDate, EndDate
      FROM Event
      WHERE
        OwnerId = :UserInfo.getUserId()
        AND ShowAs != 'Free'
        AND ((IsAllDayEvent = FALSE
        AND StartDateTime < :windowEnd
        AND EndDateTime > :windowStart)
        OR (IsAllDayEvent = TRUE
        AND ActivityDate < :endDay
        AND EndDate >= :startDay))
      WITH USER_MODE
      LIMIT 1000
    ];
    List<String> slots = new List<String>();
    for (Integer d = 0; d < 5 && slots.size() < MAX_SLOTS; d++) {
      Date day = start.addDays(d);
      Integer weekday = Math.mod(
        Date.newInstance(1900, 1, 7).daysBetween(day),
        7
      );
      if (weekday == 0 || weekday == 6) {
        continue;
      }
      // At most two per day, so the options are spread out.
      Integer perDay = 0;
      for (Integer h = FIRST_HOUR; h < LAST_HOUR && perDay < 2; h++) {
        Datetime s = Datetime.newInstance(day, Time.newInstance(h, 0, 0, 0));
        if (s <= System.now() || clashes(s, s.addMinutes(30), day, busy)) {
          continue;
        }
        slots.add(
          '- ' +
            s.format('EEE d MMM yyyy, HH:mm') +
            ' [' +
            s.format('yyyy-MM-dd HH:mm') +
            ']'
        );
        perDay++;
        if (slots.size() == MAX_SLOTS) {
          break;
        }
      }
    }
    return slots.isEmpty()
      ? 'No free weekday slots between 09:00 and 17:00 in the 5 days from ' +
        start.format() +
        '.'
      : 'Free 30-minute slots (' +
        UserInfo.getTimeZone().getID() +
        '):\n' +
        String.join(slots, '\n');
  }

  private static Boolean clashes(
    Datetime s,
    Datetime e,
    Date day,
    List<Event> busy
  ) {
    for (Event ev : busy) {
      if (ev.IsAllDayEvent) {
        if (ev.ActivityDate <= day && ev.EndDate >= day) {
          return true;
        }
      } else if (ev.StartDateTime < e && ev.EndDateTime > s) {
        return true;
      }
    }
    return false;
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    return 'Something went wrong. You may not have access to this data.';
  }
}
