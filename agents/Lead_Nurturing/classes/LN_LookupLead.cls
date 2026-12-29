/** Backs Lead_Nurturing action lookup_lead — target: "apex://LN_LookupLead" */
public with sharing class LN_LookupLead {
  public class Request {
    @InvocableVariable(
      label='Lead Id'
      description='Lead record Id'
      required=true
    )
    public String leadId;
  }
  public class Result {
    @InvocableVariable(label='Lead Record' description='The Lead record found')
    public Lead leadRecord;
    @InvocableVariable(
      label='Is Success'
      description='Whether a Lead was found'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if not found'
    )
    public String errorMessage;
  }
  @InvocableMethod(label='Lookup Lead' description='Retrieve a Lead by Id')
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    Set<String> ids = new Set<String>();
    for (Request r : requests)
      if (r.leadId != null)
        ids.add(r.leadId);
    Map<Id, Lead> byId = new Map<Id, Lead>(
      [
        SELECT Id, FirstName, LastName, Company, Status, Email, Phone
        FROM Lead
        WHERE Id IN :ids
        WITH USER_MODE
      ]
    );
    for (Request r : requests) {
      Result res = new Result();
      Lead ld = byId.get(r.leadId);
      if (ld == null) {
        res.isSuccess = false;
        res.errorMessage = 'Lead not found: ' + r.leadId;
      } else {
        res.isSuccess = true;
        res.leadRecord = ld;
      }
      out.add(res);
    }
    return out;
  }
}
