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
  @InvocableMethod(
    label='Log Activity'
    description='Create a Task on the Lead with qualification notes'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    List<Task> tasks = new List<Task>();
    for (Request r : requests) {
      tasks.add(
        new Task(
          WhoId = r.leadId,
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
    for (Database.SaveResult sr : srs) {
      Result res = new Result();
      if (sr.isSuccess()) {
        res.isSuccess = true;
        res.activityId = sr.getId();
      } else {
        res.isSuccess = false;
        res.errorMessage = sr.getErrors()[0].getMessage();
      }
      out.add(res);
    }
    return out;
  }
}
