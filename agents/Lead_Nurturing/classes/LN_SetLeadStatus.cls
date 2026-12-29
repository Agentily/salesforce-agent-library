/** Backs Lead_Nurturing action update_lead_fields — target: "apex://LN_SetLeadStatus" */
public with sharing class LN_SetLeadStatus {
  public class Request {
    @InvocableVariable(
      label='Lead Id'
      description='Lead record Id'
      required=true
    )
    public String leadId;
    @InvocableVariable(label='Status' description='New Lead Status value')
    public String status;
  }
  public class Result {
    @InvocableVariable(
      label='Updated Lead'
      description='The updated Lead record'
    )
    public Lead updatedLead;
    @InvocableVariable(
      label='Is Success'
      description='Whether the update succeeded'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if the update failed'
    )
    public String errorMessage;
  }
  @InvocableMethod(label='Set Lead Status' description='Update the Lead Status')
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    Set<String> ids = new Set<String>();
    for (Request r : requests)
      if (r.leadId != null)
        ids.add(r.leadId);
    Map<Id, Lead> byId = new Map<Id, Lead>(
      [SELECT Id, Status FROM Lead WHERE Id IN :ids WITH USER_MODE]
    );
    for (Request r : requests) {
      Result res = new Result();
      Lead ld = byId.get(r.leadId);
      if (ld == null) {
        res.isSuccess = false;
        res.errorMessage = 'Lead not found: ' + r.leadId;
        out.add(res);
        continue;
      }
      if (r.status != null && r.status != '')
        ld.Status = r.status;
      try {
        Database.update(ld, AccessLevel.USER_MODE);
        res.updatedLead = ld;
        res.isSuccess = true;
      } catch (Exception e) {
        res.isSuccess = false;
        res.errorMessage = 'Status not changed: ' + e.getMessage();
      }
      out.add(res);
    }
    return out;
  }
}
