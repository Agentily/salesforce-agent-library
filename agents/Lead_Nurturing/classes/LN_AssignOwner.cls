/** Backs Lead_Nurturing action assign_owner — target: "apex://LN_AssignOwner" */
public with sharing class LN_AssignOwner {
  public class Request {
    @InvocableVariable(
      label='Lead Id'
      description='Lead record Id'
      required=true
    )
    public String leadId;
    @InvocableVariable(
      label='Owner Id'
      description='User or Queue Id to assign as owner'
      required=true
    )
    public String ownerId;
  }
  public class Result {
    @InvocableVariable(
      label='Updated Lead'
      description='The reassigned Lead record'
    )
    public Lead updatedLead;
    @InvocableVariable(
      label='Is Success'
      description='Whether the reassignment succeeded'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if reassignment failed'
    )
    public String errorMessage;
  }
  /**
   * Reassign the Lead to a new owner or queue.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Assign Owner'
    description='Reassign the Lead to a new owner or queue'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      if (LN_LeadIds.parse(r.leadId) == null) {
        res.isSuccess = false;
        res.errorMessage = LN_LeadIds.notFound(r.leadId);
        out.add(res);
        continue;
      }
      try {
        Lead ld = new Lead(
          Id = LN_LeadIds.parse(r.leadId),
          OwnerId = (Id) r.ownerId
        );
        Database.update(ld, AccessLevel.USER_MODE);
        res.updatedLead = ld;
        res.isSuccess = true;
      } catch (Exception e) {
        res.isSuccess = false;
        res.errorMessage = 'Owner not changed: ' + safeMessage(e);
      }
      out.add(res);
    }
    return out;
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    if (e instanceof DmlException && ((DmlException) e).getNumDml() > 0) {
      return ((DmlException) e).getDmlMessage(0);
    }
    return 'Something went wrong. You may not have access to this data.';
  }
}
