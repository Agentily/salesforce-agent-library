/** Backs Lead_Nurturing action fetch_activities — target: "apex://LN_FetchActivities" */
public with sharing class LN_FetchActivities {
  public class Request {
    @InvocableVariable(
      label='Lead Id'
      description='Lead record Id'
      required=true
    )
    public String leadId;
  }
  public class Result {
    @InvocableVariable(
      label='Activities'
      description='Text summary of recent Tasks on the Lead'
    )
    public String activities;
    @InvocableVariable(
      label='Is Success'
      description='Whether the fetch succeeded'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if the fetch failed'
    )
    public String errorMessage;
  }
  /**
   * Retrieve recent Tasks for the Lead as a text summary.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Fetch Activities'
    description='Retrieve recent Tasks for the Lead as a text summary'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      Id leadId = LN_LeadIds.parse(r.leadId);
      if (
        leadId == null ||
        [SELECT COUNT() FROM Lead WHERE Id = :leadId WITH USER_MODE] == 0
      ) {
        res.isSuccess = false;
        res.activities = '';
        res.errorMessage = LN_LeadIds.notFound(r.leadId);
        out.add(res);
        continue;
      }
      List<Task> ts = [
        SELECT Subject, Description, ActivityDate, Status
        FROM Task
        WHERE WhoId = :leadId
        WITH USER_MODE
        ORDER BY ActivityDate DESC NULLS LAST
        LIMIT 20
      ];
      if (ts.isEmpty()) {
        res.activities = 'No recent activities found.';
      } else {
        List<String> lines = new List<String>();
        for (Task t : ts) {
          lines.add(
            (t.ActivityDate != null ? t.ActivityDate.format() : 'n/a') +
              ' - ' +
              t.Subject +
              (t.Description != null ? ': ' + t.Description : '')
          );
        }
        res.activities = String.join(lines, '\n');
      }
      res.isSuccess = true;
      out.add(res);
    }
    return out;
  }
}
