/** Backs Lead_Nurturing action create_task — target: "apex://LN_CreateTask" */
public with sharing class LN_CreateTask {
  public class Request {
    @InvocableVariable(
      label='Lead Id'
      description='Lead record Id'
      required=true
    )
    public String leadId;
    @InvocableVariable(label='Subject' description='Task subject')
    public String subject;
    @InvocableVariable(
      label='Due Date'
      description='Due date in yyyy-MM-dd format'
    )
    public String dueDate;
  }
  public class Result {
    @InvocableVariable(label='Task Id' description='Id of the created Task')
    public String taskId;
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
   * Create a follow-up Task on the Lead.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Create Task'
    description='Create a follow-up Task on the Lead'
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
      Task t = new Task(
        WhoId = leadId,
        Subject = (r.subject != null ? r.subject : 'Follow up'),
        Status = 'Not Started',
        Priority = 'Normal'
      );
      if (r.dueDate != null && r.dueDate != '') {
        try {
          t.ActivityDate = Date.valueOf(r.dueDate);
        } catch (Exception e) {
          // Bad date string — leave ActivityDate null and note it.
          System.debug(
            LoggingLevel.WARN,
            'LN_CreateTask: ignoring invalid dueDate ' + r.dueDate
          );
        }
      }
      tasks.add(t);
    }
    List<Database.SaveResult> srs = Database.insert(
      tasks,
      false,
      AccessLevel.USER_MODE
    );
    for (Integer i = 0; i < srs.size(); i++) {
      pending[i].isSuccess = srs[i].isSuccess();
      if (srs[i].isSuccess()) {
        pending[i].taskId = srs[i].getId();
      } else {
        pending[i].errorMessage = srs[i].getErrors()[0].getMessage();
      }
    }
    return out;
  }
}
