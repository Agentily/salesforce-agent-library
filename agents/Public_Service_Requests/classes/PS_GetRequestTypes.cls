/**
 * Backs Public_Service_Requests action get_request_types: target "apex://PS_GetRequestTypes".
 * Says what can be reported, what each type needs, and whether a request can be
 * opened now, so the agent never asks for details it cannot save.
 */
public with sharing class PS_GetRequestTypes {
  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Session Id'
      description='Messaging Session Id from the platform, never from the visitor'
    )
    public String sessionId;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Request Types'
      description='What can be reported, what each type needs and its target'
    )
    public String requestTypes = '';
    @InvocableVariable(
      label='Reports Open'
      description='Whether a request can be opened now'
    )
    public Boolean reportsOpen = false;
    @InvocableVariable(
      label='Contact Use'
      description='What optional contact details are used for'
    )
    public String contactUse = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether there is at least one request type'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why there are no request types'
    )
    public String errorMessage = '';
  }

  /**
   * Gets the request types.
   * @param requests One per conversation
   * @return The types, and whether this conversation may open a request
   */
  @InvocableMethod(
    label='Get Service Request Types'
    description='Get what can be reported and whether requests can be opened now'
  )
  public static List<Result> execute(List<Request> requests) {
    Set<String> sessionKeys = new Set<String>();
    for (Request request : requests) {
      sessionKeys.add(PS_Rules.toSessionKey(request.sessionId));
    }
    Map<String, Integer> savedBySession = PS_SystemAccess.countRequestsBySession(
      sessionKeys
    );
    String requestTypes = PS_RequestTypes.describeAll();
    Boolean isDayOpen = PS_Rules.getRequestsLeft() > 0;
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Integer savedCount = savedBySession.get(
        PS_Rules.toSessionKey(request.sessionId)
      ) ?? 0;
      Result result = new Result();
      result.requestTypes = requestTypes;
      result.contactUse = (PS_Rules.setting.Contact_Use_Text__c ?? '').trim();
      result.isSuccess = requestTypes != '';
      result.reportsOpen =
        result.isSuccess &&
        isDayOpen &&
        savedCount < PS_Rules.getConversationLimit();
      if (!result.isSuccess) {
        result.errorMessage = 'No request types are set up yet.';
      }
      results.add(result);
    }
    return results;
  }
}
