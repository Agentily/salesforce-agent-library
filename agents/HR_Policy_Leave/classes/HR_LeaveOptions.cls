/** Backs HR_Policy_Leave action get_leave_options: target "apex://HR_LeaveOptions" */
public with sharing class HR_LeaveOptions {
  public class Request {
    // Agentforce does not accept an action without an input.
    @InvocableVariable(
      label='Separator'
      description='Text to put between the leave types. Defaults to a comma.'
    )
    public String separator;
  }
  public class Result {
    @InvocableVariable(
      label='Today'
      description='Today in the running user time zone, with the weekday'
    )
    public String today;
    @InvocableVariable(
      label='Leave Types'
      description='Leave types that can be requested, separated by commas'
    )
    public String leaveTypes;
  }

  /**
   * Get today and the leave types an employee can request.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Get Leave Options'
    description='Get today and the leave types an employee can request'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      res.today =
        HR_LeaveRules.pretty(Date.today()) +
        ' (' +
        HR_LeaveRules.iso(Date.today()) +
        ')';
      res.leaveTypes = String.join(
        HR_LeaveRules.LEAVE_TYPES,
        r.separator == null ? ', ' : r.separator
      );
      out.add(res);
    }
    return out;
  }
}
