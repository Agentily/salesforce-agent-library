/** Backs Lead_Nurturing action log_activity — target: "apex://LN_LogActivity" */
public with sharing class LN_LogActivity {
  public class Request {
    @InvocableVariable(
      label='Lead Id'
      description='Lead record Id'
      required=true
    )
    public String leadId;
    @InvocableVariable(label='Subject' description='Task subject' required=true)
    public String subject;
    @InvocableVariable(
      label='Comments'
      description='Task body / qualification notes'
    )
    public String comments;
  }
  public class Result {
    @InvocableVariable(label='Activity Id' description='Id of the created Task')
    public String activityId;
    @InvocableVariable(
      label='Is Success'
      description='Whether the Task was created'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if creation failed'
    )
    public String errorMessage;
  }
  /**
   * Create a Task on the Lead with qualification notes.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Log Activity'
    description='Create a Task on the Lead with qualification notes'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    List<Task> tasks = new List<Task>();
    List<Result> pending = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      res.isSuccess = false;
      out.add(res);
      Id leadId = LN_LeadIds.parse(r.leadId);
      if (leadId == null) {
        res.errorMessage = LN_LeadIds.notFound(r.leadId);
        continue;
      }
      pending.add(res);
      tasks.add(
        new Task(
          WhoId = leadId,
          Subject = r.subject,
          Description = r.comments,
          Status = 'Completed',
          ActivityDate = Date.today()
        )
      );
    }
    List<Database.SaveResult> srs = Database.insert(
      tasks,
      false,
      AccessLevel.USER_MODE
    );
    for (Integer i = 0; i < srs.size(); i++) {
      pending[i].isSuccess = srs[i].isSuccess();
      if (srs[i].isSuccess()) {
        pending[i].activityId = srs[i].getId();
      } else {
        pending[i].errorMessage = srs[i].getErrors()[0].getMessage();
      }
    }
    return out;
  }
}
