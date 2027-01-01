/**
 * Backs Website_Lead_Concierge action get_status: target "apex://WL_GetStatus".
 * Says what is open right now, so the agent never asks for details it cannot
 * save or offers a meeting it cannot book.
 */
public with sharing class WL_GetStatus {
  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Channel'
      description='Where the conversation takes place. Always website.'
    )
    public String channel;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Details Open'
      description='Whether contact details can be taken now'
    )
    public Boolean detailsOpen = false;
    @InvocableVariable(
      label='Meetings Open'
      description='Whether meetings can be booked now'
    )
    public Boolean meetingsOpen = false;
    @InvocableVariable(
      label='Is Success'
      description='Whether the status could be read'
    )
    public Boolean isSuccess = true;
    @InvocableVariable(
      label='Error Message'
      description='Why the status could not be read. Blank when it could.'
    )
    public String errorMessage = '';
  }

  /**
   * Gets what is open now.
   * @param requests One per conversation
   * @return What is open now, the same for each request
   */
  @InvocableMethod(
    label='Get Concierge Status'
    description='Whether contact details and meetings are open now'
  )
  public static List<Result> execute(List<Request> requests) {
    Result status = new Result();
    status.detailsOpen = areDetailsOpen();
    status.meetingsOpen = areMeetingsOpen();
    List<Result> results = new List<Result>();
    for (Integer i = 0; i < requests.size(); i++) {
      results.add(status);
    }
    return results;
  }

  private static Boolean areDetailsOpen() {
    try {
      return WL_Rules.getConsentText() != '' && WL_Rules.getLeadsLeft() > 0;
    } catch (WL_Rules.SetupException setupProblem) {
      WL_Rules.logProblem('WL_GetStatus', setupProblem);
      return false;
    }
  }

  private static Boolean areMeetingsOpen() {
    try {
      return new WL_Calendar().slotMinutes > 0 &&
        WL_Rules.getMeetingsLeft() > 0;
    } catch (WL_Rules.SetupException setupProblem) {
      WL_Rules.logProblem('WL_GetStatus', setupProblem);
      return false;
    }
  }
}
