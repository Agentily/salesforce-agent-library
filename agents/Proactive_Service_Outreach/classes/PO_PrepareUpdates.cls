/**
 * Backs Proactive_Service_Outreach action prepare_updates: target "apex://PO_PrepareUpdates".
 * Prepares customer updates from approved wording for the user to review. Saves and
 * sends nothing.
 */
public with sharing class PO_PrepareUpdates {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Service Issue'
      description='Title of the service issue, part of it, or its record Id'
      required=true
    )
    public String issueRef;
    @InvocableVariable(
      label='Customers'
      description='Who to include: all, or list numbers and names separated by semicolons'
    )
    public String customers;
    @InvocableVariable(
      label='Leave Out'
      description='Who to leave out: list numbers and names separated by semicolons, or blank'
    )
    public String leaveOut;
  }

  /** The batch, or why there is none. */
  public class Result {
    @InvocableVariable(
      label='Issue Id'
      description='Id of the issue that was found'
    )
    public String issueId = '';
    @InvocableVariable(
      label='Contact Ids'
      description='Ids of the customers in the batch'
    )
    public String contactIds = '';
    @InvocableVariable(
      label='Proposal'
      description='The draft and the customers, exactly as the user must see them'
    )
    public String proposal = '';
    @InvocableVariable(
      label='Notes'
      description='Who is not in the batch, and why'
    )
    public String notes = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, in plain words'
    )
    public String errorMessage = '';
  }

  /**
   * Prepare customer updates for one issue from its approved wording, without saving or sending them.
   * @param requests The requests
   * @return One result for each request
   */
  @InvocableMethod(
    label='PO Prepare Updates'
    description='Prepare customer updates for one issue from its approved wording, without saving or sending them'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<PO_OutreachWriter.Order> orders = new List<PO_OutreachWriter.Order>();
    for (Request request : requests) {
      results.add(new Result());
      PO_OutreachWriter.Order item = new PO_OutreachWriter.Order();
      item.issueRef = request.issueRef;
      item.included = request.customers;
      item.leftOut = request.leaveOut;
      orders.add(item);
    }
    try {
      List<PO_OutreachWriter.Batch> batches = PO_OutreachWriter.write(orders);
      for (Integer i = 0; i < results.size(); i++) {
        fill(results[i], batches[i]);
      }
    } catch (PO_Text.OutreachException e) {
      failAll(results, e.getMessage());
    } catch (QueryException noAccess) {
      failAll(results, PO_Text.UNAVAILABLE);
    }
    return results;
  }

  private static void fill(Result result, PO_OutreachWriter.Batch batch) {
    result.errorMessage = batch.errorMessage;
    if (batch.errorMessage == '') {
      result.isSuccess = true;
      result.issueId = batch.issue.Id;
      result.contactIds = batch.getContactIds();
      result.proposal = batch.getProposal();
      result.notes = batch.notes;
    }
  }

  private static void failAll(List<Result> results, String errorMessage) {
    for (Result result : results) {
      result.isSuccess = false;
      result.errorMessage = errorMessage;
    }
  }
}
