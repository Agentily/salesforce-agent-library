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
  /**
   * Update the Lead Status.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(label='Set Lead Status' description='Update the Lead Status')
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    Set<Id> ids = new Set<Id>();
    for (Request r : requests) {
      ids.add(LN_LeadIds.parse(r.leadId));
    }
    ids.remove(null);
    Map<Id, Lead> byId = new Map<Id, Lead>(
      [SELECT Id, Status FROM Lead WHERE Id IN :ids WITH USER_MODE]
    );
    for (Request r : requests) {
      Result res = new Result();
      Lead ld = byId.get(LN_LeadIds.parse(r.leadId));
      if (ld == null) {
        res.isSuccess = false;
        res.errorMessage = LN_LeadIds.notFound(r.leadId);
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
        res.errorMessage = 'Status not changed: ' + safeMessage(e);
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
