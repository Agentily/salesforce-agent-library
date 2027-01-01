/**
 * Backs Complaint_Handling action log_complaint: target "apex://CH_LogComplaint".
 * Logs a confirmed complaint. Checks every rule again, and saves only what the user agreed to.
 */
public with sharing class CH_LogComplaint {
  private static final String NOT_SAVED = 'The complaint was not logged. ';

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Customer'
      description='Contact name or email, account name, or record Id. Blank to use the customer on the case'
    )
    public String customerRef;
    @InvocableVariable(
      label='Case'
      description='Case number or record Id, or blank'
    )
    public String caseRef;
    @InvocableVariable(
      label='Category'
      description='One of the complaint categories'
      required=true
    )
    public String category;
    @InvocableVariable(
      label='Channel'
      description='How the customer complained'
      required=true
    )
    public String channel;
    @InvocableVariable(
      label='Received Date'
      description='Day the complaint was received, yyyy-MM-dd'
      required=true
    )
    public String receivedDate;
    @InvocableVariable(
      label='What Happened'
      description='What happened, in the customer\'s words'
      required=true
    )
    public String whatHappened;
    @InvocableVariable(
      label='Desired Outcome'
      description='What the customer wants, in their words, or blank'
    )
    public String desiredOutcome;
    @InvocableVariable(
      label='Needs Review'
      description='yes to flag the complaint for a person to review soon, or blank'
    )
    public String needsReview;
    @InvocableVariable(
      label='Confirmed Summary'
      description='The exact text the user agreed to'
      required=true
    )
    public String confirmedSummary;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What happened, to repeat to the user'
    )
    public String message = '';
    @InvocableVariable(
      label='Complaint Number'
      description='Number of the new complaint'
    )
    public String complaintNumber = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, to tell the user'
    )
    public String errorMessage = '';
  }

  /**
   * Logs confirmed complaints.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='CH Log Complaint'
    description='Log a confirmed complaint'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<CH_ComplaintChecker.Order> orders = new List<CH_ComplaintChecker.Order>();
    for (Request request : requests) {
      results.add(new Result());
      CH_ComplaintChecker.Order item = new CH_ComplaintChecker.Order();
      item.customerRef = request.customerRef;
      item.caseRef = request.caseRef;
      item.category = request.category;
      item.channel = request.channel;
      item.receivedDate = request.receivedDate;
      item.whatHappened = request.whatHappened;
      item.desiredOutcome = request.desiredOutcome;
      item.needsReview = request.needsReview;
      orders.add(item);
    }
    try {
      saveAll(requests, CH_ComplaintChecker.check(orders), results);
    } catch (CH_TextRules.ComplaintException e) {
      failAll(results, NOT_SAVED + e.getMessage());
    } catch (QueryException e) {
      failAll(results, NOT_SAVED + CH_TextRules.UNAVAILABLE);
    } catch (DmlException e) {
      failAll(
        results,
        NOT_SAVED +
        'Salesforce did not accept it. You may not have access to create complaints, or the same complaint is already logged.'
      );
    } catch (System.SecurityException e) {
      failAll(results, NOT_SAVED + CH_TextRules.UNAVAILABLE);
    }
    return results;
  }

  // All or nothing: if Salesforce refuses one record, none is saved.
  private static void saveAll(
    List<Request> requests,
    List<CH_ComplaintChecker.Proposal> proposals,
    List<Result> results
  ) {
    List<CH_Complaint__c> records = new List<CH_Complaint__c>();
    List<Integer> positions = new List<Integer>();
    Set<String> usedKeys = new Set<String>();
    for (Integer i = 0; i < proposals.size(); i++) {
      CH_ComplaintChecker.Proposal proposal = proposals[i];
      if (proposal.errorMessage != '') {
        results[i].errorMessage = NOT_SAVED + proposal.errorMessage;
      } else if (proposal.summary != requests[i].confirmedSummary) {
        results[i].errorMessage =
          NOT_SAVED +
          'Something changed since you agreed, or this customer now has another complaint. Please check the details again.';
      } else if (!usedKeys.add(proposal.record.Duplicate_Key__c)) {
        results[i].errorMessage =
          NOT_SAVED + 'The same complaint is already being logged.';
      } else {
        records.add(proposal.record);
        positions.add(i);
      }
    }
    if (records.isEmpty()) {
      return;
    }
    Database.insert(records, true, AccessLevel.USER_MODE);
    Map<Id, CH_Complaint__c> savedById = new Map<Id, CH_Complaint__c>(
      [SELECT Id, Name FROM CH_Complaint__c WHERE Id IN :records WITH USER_MODE]
    );
    for (Integer i = 0; i < records.size(); i++) {
      Result result = results[positions[i]];
      result.isSuccess = true;
      result.complaintNumber = savedById.get(records[i].Id)?.Name ?? '';
      result.message =
        'Logged as ' +
        result.complaintNumber +
        '. Nothing was sent to the customer.' +
        (records[i].Needs_Person_Review__c
          ? ' It is flagged for a person to review. ' +
            CH_UpdateChecker.getReviewContact()
          : '');
    }
  }

  private static void failAll(List<Result> results, String errorMessage) {
    for (Result result : results) {
      result.isSuccess = false;
      result.errorMessage = errorMessage;
    }
  }
}
