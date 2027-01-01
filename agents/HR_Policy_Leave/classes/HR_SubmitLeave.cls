/**
 * Backs HR_Policy_Leave action submit_leave: target "apex://HR_SubmitLeave".
 * Logs the running user's own request as an open Task. It takes no employee
 * input, so it cannot log leave for anyone else, and it never approves leave.
 */
public with sharing class HR_SubmitLeave {
  public class Request {
    @InvocableVariable(label='Leave Type' description='Type of leave')
    public String leaveType;
    @InvocableVariable(
      label='Start Date'
      description='First day of leave, yyyy-MM-dd'
    )
    public String startDate;
    @InvocableVariable(
      label='End Date'
      description='Last day of leave, yyyy-MM-dd'
    )
    public String endDate;
  }
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What happened, to repeat to the employee'
    )
    public String message = '';
    @InvocableVariable(label='Task Id' description='Id of the logged Task')
    public String taskId = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the request was logged'
    )
    public Boolean isSuccess = false;
  }

  /**
   * Log a leave request for the running user as a Task for their manager to decide on.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Submit Leave Request'
    description='Log a leave request for the running user as a Task for their manager to decide on'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    List<Result> pending = new List<Result>();
    List<Task> tasks = new List<Task>();
    User me = [
      SELECT Name, ManagerId, Manager.IsActive
      FROM User
      WHERE Id = :UserInfo.getUserId()
      WITH USER_MODE
    ];
    Boolean hasManager = me.ManagerId != null && me.Manager.IsActive;
    for (Request r : requests) {
      Result res = new Result();
      out.add(res);
      try {
        // Checked again here, so nothing invalid is saved whoever calls it.
        HR_LeaveRules.Leave l = HR_LeaveRules.check(
          r.leaveType,
          r.startDate,
          r.endDate
        );
        tasks.add(
          new Task(
            OwnerId = hasManager ? me.ManagerId : UserInfo.getUserId(),
            Subject = ('Leave request: ' + me.Name).left(255),
            Description = l.summary() +
              '\nRequested by: ' +
              me.Name +
              '\nStatus: waiting for a decision',
            ActivityDate = l.startDate,
            Status = 'Not Started',
            Priority = 'Normal'
          )
        );
        res.message = l.summary();
        pending.add(res);
      } catch (HR_LeaveRules.LeaveException e) {
        res.message = 'The request was not logged. ' + e.getMessage();
      }
    }
    List<Database.SaveResult> saved = Database.insert(
      tasks,
      false,
      AccessLevel.USER_MODE
    );
    for (Integer i = 0; i < saved.size(); i++) {
      Result res = pending[i];
      res.isSuccess = saved[i].isSuccess();
      if (res.isSuccess) {
        res.taskId = saved[i].getId();
        res.message =
          'Logged, not yet approved: ' +
          res.message +
          (hasManager
            ? '. A task was created for your manager, who decides on it.'
            : '. You have no manager set in Salesforce, so the task is assigned to you. Please tell your manager or HR about it.');
      } else {
        res.message =
          'The request was not logged. ' + saved[i].getErrors()[0].getMessage();
      }
    }
    return out;
  }
}
