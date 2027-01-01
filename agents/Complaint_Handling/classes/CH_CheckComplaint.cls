/**
 * Backs Complaint_Handling action check_complaint: target "apex://CH_CheckComplaint".
 * Checks a complaint, shows due dates and possible duplicates. Saves nothing.
 */
public with sharing class CH_CheckComplaint {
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
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Customer Id'
      description='Id of the contact or account found'
    )
    public String customerId = '';
    @InvocableVariable(
      label='Case Id'
      description='Id of the case found, or blank'
    )
    public String caseId = '';
    @InvocableVariable(
      label='Checked Category'
      description='The exact category'
    )
    public String checkedCategory = '';
    @InvocableVariable(label='Checked Channel' description='The exact channel')
    public String checkedChannel = '';
    @InvocableVariable(
      label='Checked Date'
      description='Day received, yyyy-MM-dd'
    )
    public String checkedDate = '';
    @InvocableVariable(
      label='Checked What Happened'
      description='The text that will be saved'
    )
    public String checkedWhatHappened = '';
    @InvocableVariable(
      label='Checked Outcome'
      description='The outcome that will be saved'
    )
    public String checkedOutcome = '';
    @InvocableVariable(
      label='Checked Review'
      description='yes if the complaint will be flagged for review'
    )
    public String checkedReview = '';
    @InvocableVariable(
      label='Summary'
      description='The complaint, exactly as the user must see it'
    )
    public String summary = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, to tell the user'
    )
    public String errorMessage = '';
  }

  /**
   * Checks complaints.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='CH Check Complaint'
    description='Check a complaint, its due dates and possible duplicates, without saving it'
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
      List<CH_ComplaintChecker.Proposal> proposals = CH_ComplaintChecker.check(
        orders
      );
      for (Integer i = 0; i < results.size(); i++) {
        fill(results[i], proposals[i]);
      }
    } catch (CH_TextRules.ComplaintException e) {
      failAll(results, e.getMessage());
    } catch (QueryException e) {
      failAll(results, CH_TextRules.UNAVAILABLE);
    }
    return results;
  }

  private static void fill(Result result, CH_ComplaintChecker.Proposal item) {
    result.errorMessage = item.errorMessage;
    result.isSuccess = item.errorMessage == '';
    if (result.isSuccess) {
      result.customerId = item.customerId;
      result.caseId = item.record.Case__c == null
        ? ''
        : (String) item.record.Case__c;
      result.checkedCategory = item.record.Category__c;
      result.checkedChannel = item.record.Channel__c;
      result.checkedDate = String.valueOf(item.record.Received_Date__c);
      result.checkedWhatHappened = item.record.What_Happened__c;
      result.checkedOutcome = item.record.Desired_Outcome__c;
      result.checkedReview = item.record.Needs_Person_Review__c ? 'yes' : '';
      result.summary = item.summary;
    }
  }

  private static void failAll(List<Result> results, String errorMessage) {
    for (Result result : results) {
      result.isSuccess = false;
      result.errorMessage = errorMessage;
    }
  }
}
