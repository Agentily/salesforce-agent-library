/**
 * Backs Recruiting_Coordinator action check_interview: target "apex://RC_CheckInterview".
 * Checks an interview that is to be scheduled, moved or cancelled. Saves nothing.
 */
public with sharing class RC_CheckInterview {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Change Type'
      description='schedule, move or cancel'
      required=true
    )
    public String changeType;
    @InvocableVariable(
      label='Reference'
      description='For schedule: the application. For move or cancel: the interview.'
      required=true
    )
    public String reference;
    @InvocableVariable(
      label='Interviewer'
      description='Who holds a new interview'
    )
    public String interviewer;
    @InvocableVariable(
      label='Day'
      description='Day of the interview, yyyy-MM-dd'
    )
    public String day;
    @InvocableVariable(label='Start Time' description='Start time, HH:mm')
    public String startTime;
    @InvocableVariable(
      label='Minutes'
      description='Length in minutes, or blank for the default or current length'
    )
    public String minutes;
    @InvocableVariable(label='Format' description='Phone, Video or On site')
    public String format;
    @InvocableVariable(
      label='Time Zone'
      description='Time zone of the day and time, or blank'
    )
    public String timeZone;
  }

  /** The answer to one request. */
  public class Result {
    @InvocableVariable(
      label='Target Id'
      description='Application Id for a new interview, otherwise the interview Id'
    )
    public String targetId = '';
    @InvocableVariable(label='Interviewer Id' description='The interviewer')
    public String interviewerId = '';
    @InvocableVariable(label='Checked Day' description='Day, yyyy-MM-dd')
    public String checkedDay = '';
    @InvocableVariable(label='Checked Time' description='Start time, HH:mm')
    public String checkedTime = '';
    @InvocableVariable(label='Checked Minutes' description='Length in minutes')
    public String checkedMinutes = '';
    @InvocableVariable(
      label='Checked Format'
      description='Format of the interview'
    )
    public String checkedFormat = '';
    @InvocableVariable(
      label='Checked Zone'
      description='Time zone of the day and time'
    )
    public String checkedZone = '';
    @InvocableVariable(
      label='Summary'
      description='The change, exactly as the user must confirm it'
    )
    public String summary = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the change can be made'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the change cannot be made'
    )
    public String errorMessage = '';
  }

  /**
   * Checks changes to interviews.
   * @param requests The changes asked for
   * @return One result for each request
   */
  @InvocableMethod(
    label='RC Check Interview'
    description='Check a change to an interview against the calendar and the rules. Saves nothing.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<RC_InterviewPlanner.Plan> plans;
    String problem = '';
    try {
      plans = RC_InterviewPlanner.check(toOrders(requests), false);
    } catch (RC_Rules.RecruitingException setupProblem) {
      problem = setupProblem.getMessage();
    } catch (QueryException noAccess) {
      problem = RC_Rules.UNAVAILABLE;
    }
    for (Integer i = 0; i < requests.size(); i++) {
      Result result = new Result();
      if (plans == null) {
        result.errorMessage = problem;
      } else if (plans[i].errorMessage != '') {
        result.errorMessage = plans[i].errorMessage;
      } else {
        fill(result, plans[i]);
      }
      results.add(result);
    }
    return results;
  }

  private static void fill(Result result, RC_InterviewPlanner.Plan plan) {
    String zoneName = plan.zone.getID();
    result.targetId = plan.interview == null
      ? plan.application.Id
      : plan.interview.Id;
    result.interviewerId = plan.interviewerId;
    result.checkedDay = plan.startAt.format('yyyy-MM-dd', zoneName);
    result.checkedTime = plan.startAt.format('HH:mm', zoneName);
    result.checkedMinutes = String.valueOf(plan.minutes);
    result.checkedFormat = plan.format;
    result.checkedZone = zoneName;
    result.summary = plan.summary;
    result.isSuccess = true;
  }

  /**
   * Turns requests into orders for the planner.
   * @param requests The changes asked for
   * @return One order for each request
   */
  private static List<RC_InterviewPlanner.Order> toOrders(
    List<Request> requests
  ) {
    List<RC_InterviewPlanner.Order> orders = new List<RC_InterviewPlanner.Order>();
    for (Request request : requests) {
      RC_InterviewPlanner.Order item = new RC_InterviewPlanner.Order();
      item.changeType = request.changeType;
      item.reference = request.reference;
      item.interviewer = request.interviewer;
      item.day = request.day;
      item.startTime = request.startTime;
      item.minutes = request.minutes;
      item.format = request.format;
      item.timeZone = request.timeZone;
      orders.add(item);
    }
    return orders;
  }
}
