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
  @InvocableMethod(
    label='Create Task'
    description='Create a follow-up Task on the Lead'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    List<Task> tasks = new List<Task>();
    for (Request r : requests) {
      Task t = new Task(
        WhoId = r.leadId,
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
    for (Database.SaveResult sr : srs) {
      Result res = new Result();
      if (sr.isSuccess()) {
        res.isSuccess = true;
        res.taskId = sr.getId();
      } else {
        res.isSuccess = false;
        res.errorMessage = sr.getErrors()[0].getMessage();
      }
      out.add(res);
    }
    return out;
  }
}
