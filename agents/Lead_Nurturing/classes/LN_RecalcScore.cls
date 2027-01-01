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
    public String leadId;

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

  /**
   * Applies a delta to Lead LN_Nurture_Score__c and returns the new score.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Recalculate Lead Score'
    description='Applies a delta to Lead LN_Nurture_Score__c and returns the new score'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();

    Set<Id> ids = new Set<Id>();
    for (Request req : requests) {
      if (LN_LeadIds.parse(req.leadId) != null) {
        ids.add(LN_LeadIds.parse(req.leadId));
      }
    }

    Map<Id, Lead> leadsById = new Map<Id, Lead>();
    try {
      if (!ids.isEmpty()) {
        leadsById = new Map<Id, Lead>(
          [
            SELECT Id, LN_Nurture_Score__c
            FROM Lead
            WHERE Id IN :ids
            WITH USER_MODE
          ]
        );
      }
    } catch (QueryException e) {
      return failAll(requests.size());
    }

    List<Lead> toUpdate = new List<Lead>();
    for (Request req : requests) {
      Result r = new Result();
      Lead ld = leadsById.get(LN_LeadIds.parse(req.leadId));
      if (ld == null) {
        r.isSuccess = false;
        r.errorMessage = LN_LeadIds.notFound(req.leadId);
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
      try {
        update as user toUpdate;
      } catch (DmlException e) {
        return failAll(requests.size());
      }
    }
    return results;
  }

  // Without this, the action would crash and the agent could not say why.
  private static List<Result> failAll(Integer size) {
    List<Result> results = new List<Result>();
    for (Integer i = 0; i < size; i++) {
      Result r = new Result();
      r.isSuccess = false;
      r.errorMessage = 'The score could not be read or saved. You may not have access to the Nurture Score field.';
      results.add(r);
    }
    return results;
  }
}
