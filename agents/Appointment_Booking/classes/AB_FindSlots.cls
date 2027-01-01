/**
 * Backs Appointment_Booking action find_slots: target "apex://AB_FindSlots".
 * Returns free times only. It never says who or what is in a busy one.
 */
public with sharing class AB_FindSlots {
  private static final Integer SEARCH_DAYS = 14;

  public class Request {
    @InvocableVariable(
      label='Day'
      description='Day to look at, yyyy-MM-dd. Blank finds the next free days.'
    )
    public String day;
    @InvocableVariable(
      label='Time Zone'
      description='Customer time zone, for example Europe/Paris. Blank uses the calendar time zone.'
    )
    public String timeZone;
  }
  public class Result {
    @InvocableVariable(
      label='Slots'
      description='Today, opening hours, appointment types and free times'
    )
    public String slotsSummary = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the calendar could be read'
    )
    public Boolean isSuccess = false;
  }

  /**
   * Find free appointment times on the booking calendar.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Find Free Times'
    description='Find free appointment times on the booking calendar'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      out.add(res);
      try {
        res.slotsSummary = search(new AB_Calendar(), r);
        res.isSuccess = true;
      } catch (Exception e) {
        // Never show internal errors to a customer.
        System.debug(LoggingLevel.ERROR, 'AB_FindSlots: ' + e.getMessage());
        res.slotsSummary = 'Online booking is not available right now.';
      }
    }
    return out;
  }

  private static String search(AB_Calendar cal, Request r) {
    Date today = cal.today();
    List<String> dates = new List<String>();
    for (Integer i = 0; i < SEARCH_DAYS; i++) {
      Date d = today.addDays(i);
      dates.add(AB_Dates.prettyDate(d) + ' = ' + String.valueOf(d));
    }
    List<String> lines = new List<String>{
      'Today is ' +
      AB_Dates.prettyDate(today) +
      '.',
      'Dates: ' + String.join(dates, '; '),
      'Opening hours: ' +
      cal.hours() +
      '.',
      'Appointment types: ' + String.join(cal.types, ', ')
    };
    TimeZone theirs = null;
    Date first = today;
    Integer wanted = 3;
    try {
      theirs = cal.customerZone(r.timeZone);
      if (String.isNotBlank(r.day) && !r.day.trim().equalsIgnoreCase('none')) {
        first = AB_Dates.parseDate(r.day);
        wanted = 1;
        if (first < today) {
          throw new AB_Calendar.BookingException('That date is in the past.');
        }
        if (first > today.addDays(cal.maxDaysAhead)) {
          throw new AB_Calendar.BookingException(
            'Appointments can be booked up to ' +
              cal.maxDaysAhead +
              ' days ahead.'
          );
        }
      }
    } catch (AB_Calendar.BookingException e) {
      lines.add(e.getMessage() + ' These are the next free times instead.');
      first = today;
      wanted = 3;
    }
    if (wanted == 1) {
      List<String> onDay = cal.freeTimes(first, 1, 1, theirs);
      if (!onDay.isEmpty()) {
        lines.add('Free start times:');
        lines.addAll(onDay);
        return String.join(lines, '\n');
      }
      lines.add(
        'Nothing is free on ' +
          AB_Dates.prettyDate(first) +
          '. These are the next free times instead.'
      );
    }
    List<String> next = cal.freeTimes(first, SEARCH_DAYS, wanted, theirs);
    lines.add(
      next.isEmpty()
        ? 'No free times in the ' + SEARCH_DAYS + ' days from then.'
        : 'Free start times:'
    );
    lines.addAll(next);
    return String.join(lines, '\n');
  }
}
