/**
 * Backs Warranty_Registration actions check_claim and change_problem: target "apex://WP_CheckClaim".
 * Checks a warranty claim and words it for the customer to agree to. Saves nothing.
 * See WP_ClaimChecker for the rules.
 */
public with sharing class WP_CheckClaim {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Product Reference'
      description='Number in the product list, or the serial number'
    )
    public String productRef;
    @InvocableVariable(
      label='Problem'
      description='What is wrong, in the words of the customer'
    )
    public String problem;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Summary'
      description='What would be saved, for the customer to agree to'
    )
    public String summary = '';
    @InvocableVariable(
      label='Asset Id'
      description='Internal Id of the product'
    )
    public String assetId = '';
    @InvocableVariable(
      label='Checked Problem'
      description='Problem as it would be saved'
    )
    public String checkedProblem = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, in words for the customer'
    )
    public String errorMessage = '';
  }

  /**
   * Check a warranty claim without opening it.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='WP Check Claim'
    description='Check a warranty claim without opening it'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<WP_ClaimChecker.Claim> claims = new List<WP_ClaimChecker.Claim>();
    for (Request request : requests) {
      results.add(new Result());
      WP_ClaimChecker.Claim item = new WP_ClaimChecker.Claim();
      item.contactId = request.contactId;
      item.productRef = request.productRef;
      item.problem = request.problem;
      claims.add(item);
    }
    try {
      List<WP_ClaimChecker.Proposal> proposals = WP_ClaimChecker.check(claims);
      for (Integer i = 0; i < results.size(); i++) {
        results[i].errorMessage = proposals[i].errorMessage;
        if (proposals[i].record != null) {
          results[i].summary = proposals[i].summary;
          results[i].assetId = proposals[i].record.AssetId;
          results[i].checkedProblem = requests[i].problem.trim();
          results[i].isSuccess = true;
        }
      }
    } catch (Exception e) {
      // Customers never see internal errors.
      for (Result result : results) {
        result.isSuccess = false;
        result.errorMessage = WP_Text.TRY_LATER;
      }
    }
    return results;
  }
}
