/**
 * Invocable Apex backing the Lead_Nurturing agent's recalc_score action.
 * Wired via: target: "apex://LN_RecalcScore"
 * Applies a delta to Lead.LN_Nurture_Score__c and returns the new value.
 */
public with sharing class LN_RecalcScore {
  public class Request {
    @InvocableVariable(
      label='Lead Id'
      description='Lead record Id'
      required=true
    )
    public Id leadId;

    @InvocableVariable(
      label='Score Delta'
      description='Whole number to add to the current nurture score, may be negative'
      required=true
    )
    public String scoreDelta;
  }

  public class Result {
    @InvocableVariable(
      label='Updated Score'
      description='New nurture score after applying the delta'
    )
    public String updatedScore;

    @InvocableVariable(
      label='Is Success'
      description='Whether the update completed successfully'
    )
    public Boolean isSuccess;

    @InvocableVariable(
      label='Error Message'
      description='Error detail if the update failed'
    )
    public String errorMessage;
  }

  @InvocableMethod(
    label='Recalculate Lead Score'
    description='Applies a delta to Lead LN_Nurture_Score__c and returns the new score'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();

    Set<Id> ids = new Set<Id>();
    for (Request req : requests) {
      if (req.leadId != null)
        ids.add(req.leadId);
    }

    Map<Id, Lead> leadsById = new Map<Id, Lead>(
      [SELECT Id, LN_Nurture_Score__c FROM Lead WHERE Id IN :ids WITH USER_MODE]
    );

    List<Lead> toUpdate = new List<Lead>();
    for (Request req : requests) {
      Result r = new Result();
      Lead ld = leadsById.get(req.leadId);
      if (ld == null) {
        r.isSuccess = false;
        r.errorMessage = 'Lead not found: ' + req.leadId;
      } else {
        Decimal current = (ld.LN_Nurture_Score__c == null)
          ? 0
          : ld.LN_Nurture_Score__c;
        Integer delta;
        try {
          delta = Integer.valueOf(req.scoreDelta.trim());
        } catch (Exception e) {
          r.isSuccess = false;
          r.errorMessage = 'Score change must be a whole number.';
          results.add(r);
          continue;
        }
        Integer newScore = current.intValue() + delta;
        ld.LN_Nurture_Score__c = newScore;
        toUpdate.add(ld);
        r.isSuccess = true;
        r.updatedScore = String.valueOf(newScore);
      }
      results.add(r);
    }

    if (!toUpdate.isEmpty()) {
      update as user toUpdate;
    }
    return results;
  }
}
