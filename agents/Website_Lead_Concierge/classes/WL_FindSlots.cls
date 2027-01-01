/**
 * Backs Website_Lead_Concierge action find_slots: target "apex://WL_FindSlots".
 * Returns free times only, and only after contact details were saved in this
 * conversation.
 */
public with sharing class WL_FindSlots {
  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Booking Key'
      description='Key from the saved enquiry, passed by the script'
    )
    public String bookingKey;
    @InvocableVariable(
      label='Day'
      description='Day to look at, yyyy-MM-dd. Blank finds the next free days.'
    )
    public String day;
    @InvocableVariable(
      label='Time Zone'
      description='Visitor time zone, for example Europe/Paris. Blank uses the calendar time zone.'
    )
    public String timeZone;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Slots'
      description='Today, meeting hours and free times'
    )
    public String slotsSummary = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether free times could be read'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why there are no free times. Safe to show the visitor.'
    )
    public String errorMessage = '';
  }

  /**
   * Finds free times.
   * @param requests Days and time zones to look at
   * @return Free times for each request
   */
  @InvocableMethod(
    label='Find Free Meeting Times'
    description='Find free meeting times on the salesperson\'s calendar'
  )
  public static List<Result> execute(List<Request> requests) {
    Set<String> bookingKeys = new Set<String>();
    for (Request request : requests) {
      bookingKeys.add(request.bookingKey);
    }
    WL_Enquiries enquiries = new WL_Enquiries(bookingKeys);
    WL_Calendar calendar;
    try {
      calendar = new WL_Calendar();
    } catch (WL_Rules.SetupException setupProblem) {
      WL_Rules.logProblem('WL_FindSlots', setupProblem);
    }
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      results.add(result);
      if (calendar == null) {
        result.errorMessage = 'Meetings cannot be booked online right now.';
        continue;
      }
      try {
        enquiries.requireOpen(request.bookingKey);
        result.slotsSummary = calendar.listFree(request.day, request.timeZone);
        result.isSuccess = true;
      } catch (WL_Rules.VisitorException refusal) {
        result.errorMessage = refusal.getMessage();
      }
    }
    return results;
  }
}
