/**
 * Backs Complaint_Handling action check_update: target "apex://CH_CheckUpdate".
 * Checks a status change, note or review flag. Saves nothing.
 */
public with sharing class CH_CheckUpdate {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Complaint'
      description='Complaint number, record Id or customer name'
      required=true
    )
    public String complaintRef;
    @InvocableVariable(
      label='New Status'
      description='The status to set, or blank'
    )
    public String newStatus;
    @InvocableVariable(label='Note' description='The note to add, or blank')
    public String note;
    @InvocableVariable(
      label='Flag For Review'
      description='yes to flag the complaint for a person, or blank'
    )
    public String flagForReview;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Complaint Id'
      description='Id of the complaint found'
    )
    public String complaintId = '';
    @InvocableVariable(
      label='Checked Status'
      description='The exact status to set, or blank'
    )
    public String checkedStatus = '';
    @InvocableVariable(
      label='Checked Note'
      description='The note that will be saved, or blank'
    )
    public String checkedNote = '';
    @InvocableVariable(
      label='Checked Flag'
      description='yes if the complaint will be flagged'
    )
    public String checkedFlag = '';
    @InvocableVariable(
      label='Summary'
      description='The change, exactly as the user must see it'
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
   * Checks changes.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='CH Check Update'
    description='Check a status change, a note or a review flag on a complaint, without saving it'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<CH_UpdateChecker.Order> orders = new List<CH_UpdateChecker.Order>();
    for (Request request : requests) {
      results.add(new Result());
      CH_UpdateChecker.Order item = new CH_UpdateChecker.Order();
      item.complaintRef = request.complaintRef;
      item.newStatus = request.newStatus;
      item.note = request.note;
      item.flagForReview = request.flagForReview;
      orders.add(item);
    }
    try {
      List<CH_UpdateChecker.Proposal> proposals = CH_UpdateChecker.check(
        orders
      );
      for (Integer i = 0; i < results.size(); i++) {
        Result result = results[i];
        result.errorMessage = proposals[i].errorMessage;
        result.isSuccess = result.errorMessage == '';
        if (result.isSuccess) {
          result.complaintId = proposals[i].record.Id;
          result.checkedStatus = proposals[i].newStatus;
          result.checkedNote = proposals[i].note;
          result.checkedFlag = proposals[i].isFlag ? 'yes' : '';
          result.summary = proposals[i].summary;
        }
      }
    } catch (CH_TextRules.ComplaintException e) {
      failAll(results, e.getMessage());
    } catch (QueryException e) {
      failAll(results, CH_TextRules.UNAVAILABLE);
    }
    return results;
  }

  private static void failAll(List<Result> results, String errorMessage) {
    for (Result result : results) {
      result.isSuccess = false;
      result.errorMessage = errorMessage;
    }
  }
}
