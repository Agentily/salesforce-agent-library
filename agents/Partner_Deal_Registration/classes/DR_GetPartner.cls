/** Backs Partner_Deal_Registration action get_partner: target "apex://DR_GetPartner". Read-only. */
public with sharing class DR_GetPartner {
  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified Contact Id from the session, never from the partner'
    )
    public String contactId;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Partner Name'
      description='Company of the verified contact'
    )
    public String partnerName = '';
    @InvocableVariable(label='Today' description='Today as yyyy-MM-dd')
    public String today = String.valueOf(Date.today());
    @InvocableVariable(
      label='Is Success'
      description='Whether the contact works for an active partner'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why not. Safe to show the partner.'
    )
    public String errorMessage = '';
  }

  /**
   * Checks that contacts work for an active partner.
   * @param requests Verified contacts
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='Get Deal Registration Partner'
    description='Check that the verified contact works for an active partner'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<String> contactIds = new List<String>();
    for (Request request : requests) {
      contactIds.add(request.contactId);
    }
    Map<Id, DR_Partners.Partner> partners = new Map<Id, DR_Partners.Partner>();
    String refusal = DR_Partners.NOT_ACTIVE;
    try {
      partners = DR_Partners.findAll(contactIds);
    } catch (Exception problem) {
      DR_Rules.logProblem('DR_GetPartner', problem);
      refusal = DR_Rules.UNAVAILABLE;
    }
    for (String contactId : contactIds) {
      DR_Partners.Partner partner = partners.get(
        DR_Partners.toContactId(contactId)
      );
      Result result = new Result();
      result.isSuccess = partner != null;
      result.partnerName = partner?.name ?? '';
      result.errorMessage = partner == null ? refusal : '';
      results.add(result);
    }
    return results;
  }
}
