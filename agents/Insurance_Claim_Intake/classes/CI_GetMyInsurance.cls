/**
 * Backs Insurance_Claim_Intake action get_my_insurance: target "apex://CI_GetMyInsurance".
 * Shows the verified policyholder's own policies and claims, the types of loss,
 * and the document lists. Read-only.
 */
public with sharing class CI_GetMyInsurance {
  private static final Integer MAX_POLICIES = 20;
  private static final Integer MAX_CLAIMS = 10;

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Policies'
      description='Policies of this customer with their dates'
    )
    public String policies = '';
    @InvocableVariable(
      label='Claims'
      description='Claims this customer reported, with their status'
    )
    public String claims = '';
    @InvocableVariable(
      label='Loss Types'
      description='Types of loss that can be reported'
    )
    public String lossTypes = '';
    @InvocableVariable(
      label='Document Lists'
      description='Documents needed for each type of loss'
    )
    public String documentLists = '';
    @InvocableVariable(
      label='Today'
      description='Today with its weekday, and as yyyy-MM-dd'
    )
    public String today = '';
    @InvocableVariable(
      label='Has Policies'
      description='Whether this customer has at least one policy'
    )
    public Boolean hasPolicies = false;
    @InvocableVariable(
      label='Is Success'
      description='Whether the data was read, even if there are no policies or claims'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when it was not'
    )
    public String errorMessage = '';
  }

  /**
   * Shows policies, claims and document lists.
   * @param requests One entry per customer
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='CI Get My Insurance'
    description='Show the verified contact\'s own policies and claims, the types of loss and the document lists'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    Set<Id> contactIds = new Set<Id>();
    for (Request request : requests) {
      results.add(new Result());
      contactIds.add(CI_TextRules.toContactId(request.contactId));
    }
    contactIds.remove(null);
    try {
      Map<Id, List<CI_Policy__c>> policies = CI_Records.getPolicies(contactIds);
      Map<Id, List<CI_Claim__c>> claims = CI_Records.getClaims(contactIds);
      for (Integer i = 0; i < results.size(); i++) {
        Id contactId = CI_TextRules.toContactId(requests[i].contactId);
        if (contactId == null) {
          results[i].errorMessage = 'No insurance was found for you.';
        } else {
          fill(results[i], policies.get(contactId), claims.get(contactId));
        }
      }
    } catch (Exception e) {
      // Never show an internal error to a customer.
      for (Integer i = 0; i < results.size(); i++) {
        results[i] = new Result();
        results[i].errorMessage = CI_TextRules.TRY_LATER;
      }
    }
    return results;
  }

  private static void fill(
    Result result,
    List<CI_Policy__c> policies,
    List<CI_Claim__c> claims
  ) {
    result.policies = listPolicies(policies);
    result.claims = listClaims(claims);
    result.lossTypes = CI_LossTypes.getNames();
    result.documentLists = CI_LossTypes.getAllDocuments();
    result.today =
      CI_TextRules.formatLongDay(Date.today()) +
      ' (' +
      String.valueOf(Date.today()) +
      ')';
    result.hasPolicies = !policies.isEmpty();
    result.isSuccess = true;
  }

  private static String listPolicies(List<CI_Policy__c> policies) {
    List<String> lines = new List<String>();
    for (CI_Policy__c policy : policies) {
      if (lines.size() < MAX_POLICIES) {
        lines.add(
          '- Policy ' +
            policy.Name +
            ': ' +
            policy.Policy_Type__c +
            (String.isBlank(policy.Insured_Item__c)
              ? ''
              : ', ' + policy.Insured_Item__c) +
            ', from ' +
            CI_TextRules.formatDay(policy.Start_Date__c) +
            ' to ' +
            CI_TextRules.formatDay(policy.End_Date__c)
        );
      }
    }
    return withCount(lines, policies.size(), 'policies');
  }

  private static String listClaims(List<CI_Claim__c> claims) {
    List<String> lines = new List<String>();
    for (CI_Claim__c claim : claims) {
      if (lines.size() < MAX_CLAIMS) {
        lines.add(
          '- Claim ' +
            claim.Name +
            ': ' +
            claim.Loss_Type__c +
            ' on ' +
            CI_TextRules.formatDay(claim.Loss_Date__c) +
            ', policy ' +
            claim.Policy__r.Name +
            ', reported on ' +
            CI_TextRules.formatDay(claim.CreatedDate.date()) +
            ', status: ' +
            claim.Status__c +
            (claim.Urgent__c ? ', marked urgent for a person' : '')
        );
      }
    }
    return withCount(lines, claims.size(), 'claims');
  }

  private static String withCount(
    List<String> lines,
    Integer total,
    String what
  ) {
    if (lines.isEmpty()) {
      return 'No ' + what + ' found for this customer.';
    }
    return String.join(lines, '\n') +
      (total > lines.size()
        ? '\nOnly the latest ' +
          lines.size() +
          ' of ' +
          total +
          ' ' +
          what +
          ' are listed.'
        : '');
  }
}
