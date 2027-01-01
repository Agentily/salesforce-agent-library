/**
 * Backs Recruiting_Coordinator action find_times: target "apex://RC_FindTimes".
 * Lists times at which an interviewer is free. Never says what the other times are taken by.
 */
public with sharing class RC_FindTimes {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Interviewer'
      description='Name or record Id of the interviewer'
    )
    public String interviewer;
    @InvocableVariable(
      label='Day'
      description='Day to look at, yyyy-MM-dd, or blank for the next free days'
    )
    public String day;
    @InvocableVariable(
      label='Minutes'
      description='Length in minutes, or blank for the default'
    )
    public String minutes;
    @InvocableVariable(
      label='Time Zone'
      description='Time zone to show the times in, or blank'
    )
    public String timeZone;
  }

  /** The answer to one request. */
  public class Result {
    @InvocableVariable(
      label='Free Times'
      description='Free start times, with the time zone'
    )
    public String freeTimes = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the calendar was read'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why there are no times'
    )
    public String errorMessage = '';
  }

  /**
   * Lists free times.
   * @param requests Interviewers and days to look at
   * @return One result for each request
   */
  @InvocableMethod(
    label='RC Find Interview Times'
    description='List free start times of one interviewer (read-only)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Integer i = 0; i < requests.size(); i++) {
      results.add(new Result());
    }
    try {
      fillAll(requests, results);
    } catch (RC_Rules.RecruitingException setupProblem) {
      failAll(results, setupProblem.getMessage());
    } catch (QueryException noAccess) {
      failAll(results, RC_Rules.UNAVAILABLE);
    }
    return results;
  }

  private static void fillAll(List<Request> requests, List<Result> results) {
    List<String> names = new List<String>();
    for (Request request : requests) {
      names.add(request.interviewer);
    }
    List<RC_Finder.Match> interviewers = RC_Finder.findInterviewers(names);
    Set<Id> interviewerIds = new Set<Id>();
    for (RC_Finder.Match match : interviewers) {
      if (match.record != null) {
        interviewerIds.add(match.record.Id);
      }
    }
    RC_Calendar calendar = new RC_Calendar(interviewerIds);
    for (Integer i = 0; i < requests.size(); i++) {
      Result result = results[i];
      if (interviewers[i].record == null) {
        result.errorMessage = interviewers[i].errorMessage;
        continue;
      }
      try {
        result.freeTimes =
          ((User) interviewers[i].record).Name +
          '. ' +
          calendar.listFree(
            interviewers[i].record.Id,
            RC_Rules.tidy(requests[i].day) == ''
              ? null
              : RC_Clock.parseDate(requests[i].day),
            RC_Calendar.parseLength(requests[i].minutes),
            RC_Calendar.parseZone(requests[i].timeZone, RC_Rules.getZone())
          );
        result.isSuccess = true;
      } catch (RC_Rules.RecruitingException refusal) {
        result.errorMessage = refusal.getMessage();
      }
    }
  }

  private static void failAll(List<Result> results, String reason) {
    for (Result result : results) {
      result.isSuccess = false;
      result.errorMessage = reason;
    }
  }
}
