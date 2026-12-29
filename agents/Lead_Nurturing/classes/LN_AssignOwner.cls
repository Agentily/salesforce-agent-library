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
  @InvocableMethod(
    label='Assign Owner'
    description='Reassign the Lead to a new owner or queue'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      try {
        Lead ld = new Lead(Id = (Id) r.leadId, OwnerId = (Id) r.ownerId);
        Database.update(ld, AccessLevel.USER_MODE);
        res.updatedLead = ld;
        res.isSuccess = true;
      } catch (Exception e) {
        res.isSuccess = false;
        res.errorMessage = 'Owner not changed: ' + e.getMessage();
      }
      out.add(res);
    }
    return out;
  }
}
