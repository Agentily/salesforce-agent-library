/**
 * Backs Complaint_Handling action save_draft: target "apex://CH_SaveDraft".
 * Saves the exact draft the user agreed to on the complaint. Never sends anything.
 */
public with sharing class CH_SaveDraft {
  private static final String NOT_SAVED = 'The draft was not saved. ';

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Complaint Id'
      description='Complaint Id returned by CH_PrepareDraft'
      required=true
    )
    public String complaintRef;
    @InvocableVariable(
      label='Kind'
      description='acknowledgement or response'
      required=true
    )
    public String kind;
    @InvocableVariable(
      label='Decision'
      description='The approved decision in the words of the user, or blank'
    )
    public String decision;
    @InvocableVariable(
      label='Is Decision Approved'
      description='yes only if the user said the decision is already approved, or blank'
    )
    public String isDecisionApproved;
    @InvocableVariable(
      label='Confirmed Draft'
      description='The exact draft the user agreed to'
      required=true
    )
    public String confirmedDraft;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What happened, to repeat to the user'
    )
    public String message = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, to tell the user'
    )
    public String errorMessage = '';
  }

  /**
   * Saves confirmed drafts.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='CH Save Draft'
    description='Save a confirmed draft on its complaint. Sends nothing'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<CH_DraftWriter.Order> orders = new List<CH_DraftWriter.Order>();
    List<String> references = new List<String>();
    for (Request request : requests) {
      results.add(new Result());
      CH_DraftWriter.Order item = new CH_DraftWriter.Order();
      item.complaintRef = request.complaintRef;
      item.kind = request.kind;
      item.decision = request.decision;
      item.isDecisionApproved = request.isDecisionApproved;
      orders.add(item);
      references.add(request.complaintRef);
    }
    try {
      CH_ComplaintFinder.lock(references);
      saveAll(requests, CH_DraftWriter.write(orders), results);
    } catch (CH_TextRules.ComplaintException e) {
      failAll(results, NOT_SAVED + e.getMessage());
    } catch (QueryException e) {
      failAll(results, NOT_SAVED + CH_TextRules.UNAVAILABLE);
    } catch (DmlException e) {
      failAll(results, NOT_SAVED + CH_TextRules.NOT_ACCEPTED);
    } catch (System.SecurityException e) {
      failAll(results, NOT_SAVED + CH_TextRules.UNAVAILABLE);
    }
    return results;
  }

  // All or nothing: if Salesforce refuses one record, none is saved.
  private static void saveAll(
    List<Request> requests,
    List<CH_DraftWriter.Draft> drafts,
    List<Result> results
  ) {
    Set<String> usedKeys = loadSavedDrafts(drafts);
    List<CH_Complaint_Entry__c> entries = new List<CH_Complaint_Entry__c>();
    for (Integer i = 0; i < drafts.size(); i++) {
      CH_DraftWriter.Draft item = drafts[i];
      if (item.errorMessage != '') {
        results[i].errorMessage = NOT_SAVED + item.errorMessage;
      } else if (item.text != requests[i].confirmedDraft) {
        results[i].errorMessage =
          NOT_SAVED +
          'The complaint changed since you saw the draft. Please ask for a new one.';
      } else if (!usedKeys.add(toKey(item.record.Id, item.text))) {
        results[i].errorMessage =
          NOT_SAVED +
          'The same draft is already saved on ' +
          item.record.Name +
          '.';
      } else {
        entries.add(
          new CH_Complaint_Entry__c(
            Complaint__c = item.record.Id,
            Type__c = item.entryType,
            Details__c = item.text
          )
        );
        results[i].isSuccess = true;
        results[i].message =
          'The draft is saved on ' +
          item.record.Name +
          ', under Notes and Drafts. Nothing was sent. A person must review it. Whoever sends it then records the sent date on the complaint.';
      }
    }
    Database.insert(entries, true, AccessLevel.USER_MODE);
  }

  private static Set<String> loadSavedDrafts(
    List<CH_DraftWriter.Draft> drafts
  ) {
    Set<Id> complaintIds = new Set<Id>();
    for (CH_DraftWriter.Draft item : drafts) {
      if (item.errorMessage == '') {
        complaintIds.add(item.record.Id);
      }
    }
    Set<String> keys = new Set<String>();
    if (complaintIds.isEmpty()) {
      return keys;
    }
    for (CH_Complaint_Entry__c entry : [
      SELECT Complaint__c, Details__c
      FROM CH_Complaint_Entry__c
      WHERE
        Complaint__c IN :complaintIds
        AND Type__c IN (
          :CH_DraftWriter.ACKNOWLEDGEMENT,
          :CH_DraftWriter.RESPONSE
        )
      WITH USER_MODE
      ORDER BY CreatedDate DESC
      LIMIT 500
    ]) {
      keys.add(
        toKey(entry.Complaint__c, CH_TextRules.cleanText(entry.Details__c))
      );
    }
    return keys;
  }

  private static String toKey(Id complaintId, String text) {
    return complaintId + '|' + text;
  }

  private static void failAll(List<Result> results, String errorMessage) {
    for (Result result : results) {
      result.isSuccess = false;
      result.message = '';
      result.errorMessage = errorMessage;
    }
  }
}
