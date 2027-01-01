/** Backs HR_Policy_Leave action check_leave: target "apex://HR_CheckLeave". Saves nothing. */
public with sharing class HR_CheckLeave {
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
    @InvocableVariable(label='Checked Type' description='Matched leave type')
    public String checkedType = '';
    @InvocableVariable(
      label='Checked Start'
      description='Checked first day, yyyy-MM-dd'
    )
    public String checkedStart = '';
    @InvocableVariable(
      label='Checked End'
      description='Checked last day, yyyy-MM-dd'
    )
    public String checkedEnd = '';
    @InvocableVariable(
      label='Summary'
      description='Request summary for the employee to confirm. Blank if the check failed.'
    )
    public String summary = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the request passed the checks'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the request failed the checks'
    )
    public String errorMessage = '';
  }

  /**
   * Check the type and dates of a leave request without saving anything.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Check Leave Request'
    description='Check the type and dates of a leave request without saving anything'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      try {
        HR_LeaveRules.Leave l = HR_LeaveRules.check(
          r.leaveType,
          r.startDate,
          r.endDate
        );
        res.checkedType = l.leaveType;
        res.checkedStart = HR_LeaveRules.iso(l.startDate);
        res.checkedEnd = HR_LeaveRules.iso(l.endDate);
        res.summary = l.summary();
        res.isSuccess = true;
      } catch (HR_LeaveRules.LeaveException e) {
        res.errorMessage = e.getMessage();
      }
      out.add(res);
    }
    return out;
  }
}
