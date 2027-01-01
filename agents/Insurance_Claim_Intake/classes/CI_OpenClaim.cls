/**
 * Backs Insurance_Claim_Intake action open_claim: target "apex://CI_OpenClaim".
 * Opens a confirmed claim. The only save to claims in this agent. Checks every
 * rule again with the policies locked, and saves only what the customer agreed to.
 */
public with sharing class CI_OpenClaim {
  private static final String NOT_OPENED = 'The claim was not opened. ';

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Policy Number'
      description='Number of one of the customer\'s own policies'
      required=true
    )
    public String policyNumber;
    @InvocableVariable(
      label='Loss Type'
      description='One of the types of loss from Get My Insurance'
      required=true
    )
    public String lossType;
    @InvocableVariable(
      label='Loss Date'
      description='Day of the loss, yyyy-MM-dd'
      required=true
    )
    public String lossDate;
    @InvocableVariable(
      label='Loss Place'
      description='Where it happened'
      required=true
    )
    public String lossPlace;
    @InvocableVariable(
      label='What Happened'
      description='What happened, in the customer\'s words, without health details'
      required=true
    )
    public String whatHappened;
    @InvocableVariable(
      label='Someone Hurt'
      description='yes, no or not known'
      required=true
    )
    public String someoneHurt;
    @InvocableVariable(
      label='In Danger'
      description='yes if anyone may be in danger right now, or blank'
    )
    public String inDanger;
    @InvocableVariable(
      label='Outside Reference'
      description='Police or other reference, or blank'
    )
    public String outsideReference;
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
      label='Claim Number'
      description='Reference of the new claim'
    )
    public String claimNumber = '';
    @InvocableVariable(
      label='Message'
      description='What happened, to repeat to the customer'
    )
    public String message = '';
    @InvocableVariable(
      label='Documents'
      description='Documents needed for this type of loss'
    )
    public String documents = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the claim was opened'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when it was not'
    )
    public String errorMessage = '';
  }

  /**
   * Opens confirmed claims.
   * @param requests One entry per claim
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='CI Open Claim'
    description='Open a claim for the verified contact. Only after a clear yes'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<CI_ClaimChecker.Report> reports = new List<CI_ClaimChecker.Report>();
    for (Request request : requests) {
      results.add(new Result());
      CI_ClaimChecker.Report report = new CI_ClaimChecker.Report();
      report.contactId = request.contactId;
      report.policyNumber = request.policyNumber;
      report.lossType = request.lossType;
      report.lossDate = request.lossDate;
      report.lossPlace = request.lossPlace;
      report.whatHappened = request.whatHappened;
      report.someoneHurt = request.someoneHurt;
      report.inDanger = request.inDanger;
      report.outsideReference = request.outsideReference;
      reports.add(report);
    }
    try {
      CI_Records.lockPolicies(CI_ClaimChecker.getContactIds(reports));
      saveAll(requests, CI_ClaimChecker.check(reports), results);
    } catch (Exception e) {
      // Never show an internal error to a customer.
      for (Integer i = 0; i < results.size(); i++) {
        results[i] = new Result();
        results[i].errorMessage = NOT_OPENED + CI_TextRules.TRY_LATER;
      }
    }
    return results;
  }

  // All or nothing: if Salesforce refuses one claim, none is saved.
  private static void saveAll(
    List<Request> requests,
    List<CI_ClaimChecker.Proposal> proposals,
    List<Result> results
  ) {
    List<CI_Claim__c> claims = new List<CI_Claim__c>();
    List<Result> claimResults = new List<Result>();
    Set<String> usedKeys = new Set<String>();
    for (Integer i = 0; i < proposals.size(); i++) {
      CI_ClaimChecker.Proposal proposal = proposals[i];
      if (proposal.claim == null) {
        results[i].errorMessage = NOT_OPENED + proposal.errorMessage;
      } else if (proposal.summary != requests[i].confirmedSummary) {
        results[i].errorMessage =
          NOT_OPENED +
          'Something changed since you agreed. Please check the details again.';
      } else if (!usedKeys.add(CI_ClaimChecker.toKey(proposal.claim))) {
        results[i].errorMessage =
          NOT_OPENED + 'The same loss is already being reported.';
      } else {
        claims.add(proposal.claim);
        claimResults.add(results[i]);
      }
    }
    Map<Id, String> numbersById = CI_Records.openClaims(claims);
    for (Integer i = 0; i < claims.size(); i++) {
      Result result = claimResults[i];
      result.isSuccess = true;
      result.claimNumber = numbersById.get(claims[i].Id);
      result.documents = CI_LossTypes.getDocuments(claims[i].Loss_Type__c);
      result.message =
        'The claim is open. Its reference is ' +
        result.claimNumber +
        '. A person will review it.' +
        (claims[i].Urgent__c ? ' It is marked urgent for a person.' : '') +
        (claims[i].Outside_Policy_Dates__c
          ? ' It is flagged because the date is outside the policy dates on record.'
          : '') +
        ' This records your report and is not a decision.';
    }
  }
}
