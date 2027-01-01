/**
 * Backs Website_Lead_Concierge action check_meeting: target "apex://WL_CheckMeeting".
 * Checks a time without booking it. A refusal comes with free times to offer.
 */
public with sharing class WL_CheckMeeting {
  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Booking Key'
      description='Key from the saved enquiry, passed by the script'
    )
    public String bookingKey;
    @InvocableVariable(
      label='Day'
      description='Day the visitor chose, yyyy-MM-dd'
    )
    public String day;
    @InvocableVariable(
      label='Start Time'
      description='Start time the visitor chose, 24-hour HH:mm'
    )
    public String startTime;
    @InvocableVariable(
      label='Time Zone'
      description='Time zone of that day and time. Blank uses the calendar time zone.'
    )
    public String timeZone;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Summary'
      description='The meeting to confirm. Blank if the time cannot be booked.'
    )
    public String summary = '';
    @InvocableVariable(
      label='Start Code'
      description='The checked start time, for the script to book'
    )
    public String startCode = '';
    @InvocableVariable(
      label='Checked Zone'
      description='Visitor time zone. Blank when it is the calendar time zone.'
    )
    public String checkedZone = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the time can be booked'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the time cannot be booked, with free times. Safe to show the visitor.'
    )
    public String errorMessage = '';
  }

  /**
   * Checks times without booking them.
   * @param requests Times the visitors chose
   * @return The meeting to confirm, or why it is not possible
   */
  @InvocableMethod(
    label='Check Meeting Time'
    description='Check a meeting time without booking it'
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
      WL_Rules.logProblem('WL_CheckMeeting', setupProblem);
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
        checkTime(calendar, request, result);
      } catch (WL_Rules.VisitorException refusal) {
        result.errorMessage = refusal.getMessage();
      }
    }
    return results;
  }

  private static void checkTime(
    WL_Calendar calendar,
    Request request,
    Result result
  ) {
    try {
      TimeZone visitorZone = calendar.parseVisitorZone(request.timeZone);
      Datetime startAt = calendar.parseFreeStart(
        request.day,
        request.startTime,
        visitorZone
      );
      result.summary = calendar.describe(startAt, visitorZone);
      result.startCode = String.valueOf(startAt.getTime());
      result.checkedZone = visitorZone?.getID() ?? '';
      result.isSuccess = true;
    } catch (WL_Rules.VisitorException refusal) {
      result.errorMessage =
        refusal.getMessage() +
        '\n' +
        calendar.listFree(request.day, request.timeZone);
    }
  }
}
