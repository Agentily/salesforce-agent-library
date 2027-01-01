/**
 * Backs Recruiting_Coordinator action prepare_draft: target "apex://RC_PrepareDraft".
 * Writes a candidate update from approved wording and recorded facts. Saves and sends nothing.
 */
public with sharing class RC_PrepareDraft {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Application'
      description='Candidate name, application number or record Id'
      required=true
    )
    public String application;
    @InvocableVariable(
      label='Kind'
      description='received, interview, delay or decision'
      required=true
    )
    public String kind;
  }

  /** The answer to one request. */
  public class Result {
    @InvocableVariable(
      label='Application Id'
      description='The application the draft is for'
    )
    public String applicationId = '';
    @InvocableVariable(label='Checked Kind' description='Kind of update')
    public String checkedKind = '';
    @InvocableVariable(
      label='Proposal'
      description='The whole draft, exactly as the user must confirm it'
    )
    public String proposal = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether a draft was written'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why there is no draft'
    )
    public String errorMessage = '';
  }

  /**
   * Writes drafts.
   * @param requests The updates asked for
   * @return One result for each request
   */
  @InvocableMethod(
    label='RC Prepare Candidate Update'
    description='Write a draft update for one candidate. Saves and sends nothing.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<RC_DraftWriter.Order> orders = new List<RC_DraftWriter.Order>();
    for (Request request : requests) {
      orders.add(new RC_DraftWriter.Order(request.application, request.kind));
      results.add(new Result());
    }
    try {
      List<RC_DraftWriter.Draft> drafts = RC_DraftWriter.write(orders);
      for (Integer i = 0; i < drafts.size(); i++) {
        results[i].errorMessage = drafts[i].errorMessage;
        if (drafts[i].errorMessage == '') {
          results[i].applicationId = drafts[i].application.Id;
          results[i].checkedKind = drafts[i].kind;
          results[i].proposal = drafts[i].proposal;
          results[i].isSuccess = true;
        }
      }
    } catch (QueryException noAccess) {
      for (Result result : results) {
        result.errorMessage = RC_Rules.UNAVAILABLE;
      }
    }
    return results;
  }
}
