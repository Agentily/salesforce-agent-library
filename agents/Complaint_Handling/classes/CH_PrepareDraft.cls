/**
 * Backs Complaint_Handling action prepare_draft: target "apex://CH_PrepareDraft".
 * Writes an acknowledgement or response draft. Saves and sends nothing.
 */
public with sharing class CH_PrepareDraft {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Complaint'
      description='Complaint number, record Id or customer name'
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
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Complaint Id'
      description='Id of the complaint found'
    )
    public String complaintId = '';
    @InvocableVariable(
      label='Checked Kind'
      description='acknowledgement or response'
    )
    public String checkedKind = '';
    @InvocableVariable(
      label='Checked Decision'
      description='The decision in the draft, or blank'
    )
    public String checkedDecision = '';
    @InvocableVariable(
      label='Checked Approval'
      description='yes if the draft contains a decision said to be approved'
    )
    public String checkedApproval = '';
    @InvocableVariable(
      label='Draft'
      description='The whole draft, exactly as the user must see it'
    )
    public String draft = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, to tell the user'
    )
    public String errorMessage = '';
  }

  /**
   * Writes drafts.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='CH Prepare Draft'
    description='Write an acknowledgement or response draft from the facts on a complaint, without saving or sending it'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<CH_DraftWriter.Order> orders = new List<CH_DraftWriter.Order>();
    for (Request request : requests) {
      results.add(new Result());
      CH_DraftWriter.Order item = new CH_DraftWriter.Order();
      item.complaintRef = request.complaintRef;
      item.kind = request.kind;
      item.decision = request.decision;
      item.isDecisionApproved = request.isDecisionApproved;
      orders.add(item);
    }
    try {
      List<CH_DraftWriter.Draft> drafts = CH_DraftWriter.write(orders);
      for (Integer i = 0; i < results.size(); i++) {
        Result result = results[i];
        result.errorMessage = drafts[i].errorMessage;
        result.isSuccess = result.errorMessage == '';
        if (result.isSuccess) {
          result.complaintId = drafts[i].record.Id;
          result.checkedKind = CH_TextRules.clean(requests[i].kind)
            .toLowerCase();
          result.checkedDecision = drafts[i].decision;
          result.checkedApproval = drafts[i].decision == '' ? '' : 'yes';
          result.draft = drafts[i].text;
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
