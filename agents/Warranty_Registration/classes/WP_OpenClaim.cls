/**
 * Backs Warranty_Registration action open_claim: target "apex://WP_OpenClaim".
 * Opens a confirmed warranty claim as a case for a person to handle. It never promises a repair, replacement or refund.
 * Checks every rule again with the product locked, so two chats cannot open two claims for it.
 *
 * `without sharing` + SYSTEM_MODE: the agent user has no access to assets or cases. See WP_CustomerProducts.
 */
public without sharing class WP_OpenClaim {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Asset Id'
      description='Id returned by WP Check Claim, never from the customer'
      required=true
    )
    public String assetId;
    @InvocableVariable(
      label='Problem'
      description='Problem the customer agreed to'
      required=true
    )
    public String problem;
    @InvocableVariable(
      label='Confirmed Summary'
      description='The exact text the customer agreed to'
      required=true
    )
    public String confirmedSummary;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What was opened, to repeat to the customer'
    )
    public String message = '';
    @InvocableVariable(
      label='Claim Number'
      description='Case number of the new claim'
    )
    public String claimNumber = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, in words for the customer'
    )
    public String errorMessage = '';
  }

  /**
   * Open a warranty claim for the verified customer. Only after a clear yes.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='WP Open Claim'
    description='Open a warranty claim for the verified customer. Only after a clear yes'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<WP_ClaimChecker.Claim> claims = new List<WP_ClaimChecker.Claim>();
    Set<Id> assetIds = new Set<Id>();
    for (Request request : requests) {
      results.add(new Result());
      WP_ClaimChecker.Claim item = new WP_ClaimChecker.Claim();
      item.contactId = request.contactId;
      item.productRef = request.assetId;
      item.problem = request.problem;
      claims.add(item);
      assetIds.add(WP_Text.toId(request.assetId, Asset.SObjectType));
    }
    assetIds.remove(null);
    try {
      lockProducts(assetIds);
      save(requests, WP_ClaimChecker.check(claims), results);
    } catch (Exception e) {
      // Customers never see internal errors.
      for (Result result : results) {
        result.isSuccess = false;
        result.message = '';
        result.errorMessage = WP_Text.TRY_LATER;
      }
    }
    return results;
  }

  private static void lockProducts(Set<Id> assetIds) {
    if (!assetIds.isEmpty()) {
      List<Asset> locked = [
        SELECT Id
        FROM Asset
        WHERE Id IN :assetIds
        WITH SYSTEM_MODE
        FOR UPDATE
      ];
    }
  }

  private static void save(
    List<Request> requests,
    List<WP_ClaimChecker.Proposal> proposals,
    List<Result> results
  ) {
    List<Case> records = new List<Case>();
    List<Integer> positions = new List<Integer>();
    Set<Id> usedAssets = new Set<Id>();
    for (Integer i = 0; i < proposals.size(); i++) {
      WP_ClaimChecker.Proposal proposal = proposals[i];
      if (proposal.record == null) {
        results[i].errorMessage = proposal.errorMessage;
      } else if (proposal.summary != requests[i].confirmedSummary) {
        results[i]
          .errorMessage = 'Something changed since you agreed. Please check the details again.';
      } else if (!usedAssets.add(proposal.record.AssetId)) {
        results[i]
          .errorMessage = 'A claim for this product is already being opened.';
      } else {
        records.add(proposal.record);
        positions.add(i);
      }
    }
    Database.DMLOptions options = new Database.DMLOptions();
    // Hands the case to a person through the org's active assignment rule.
    options.assignmentRuleHeader.useDefaultRule = true;
    options.emailHeader.triggerAutoResponseEmail = false;
    options.optAllOrNone = false;
    List<Database.SaveResult> saved = Database.insert(
      records,
      options,
      AccessLevel.SYSTEM_MODE
    );
    Map<Id, Case> savedById = new Map<Id, Case>(
      [
        SELECT Id, CaseNumber
        FROM Case
        WHERE Id IN :records
        WITH SYSTEM_MODE
      ]
    );
    for (Integer i = 0; i < saved.size(); i++) {
      Result result = results[positions[i]];
      result.isSuccess = saved[i].isSuccess();
      if (result.isSuccess) {
        result.claimNumber = savedById.get(records[i].Id)?.CaseNumber ?? '';
        result.message =
          'Opened warranty claim ' +
          result.claimNumber +
          '. A person will review it and decide what happens next.';
      } else {
        result.errorMessage = WP_Text.TRY_LATER;
      }
    }
  }
}
