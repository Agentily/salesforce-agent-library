/**
 * Backs Insurance_Claim_Intake action check_claim: target "apex://CI_CheckClaim".
 * Checks a first report of a loss and words it for the customer to confirm. Saves nothing.
 */
public with sharing class CI_CheckClaim {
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
  }

  /** One result. The checked values are exactly what would be saved. */
  public class Result {
    @InvocableVariable(
      label='Summary'
      description='The report, exactly as the customer must see it'
    )
    public String summary = '';
    @InvocableVariable(
      label='Checked Policy'
      description='Number of the policy found'
    )
    public String checkedPolicy = '';
    @InvocableVariable(
      label='Checked Type'
      description='The exact type of loss'
    )
    public String checkedType = '';
    @InvocableVariable(
      label='Checked Date'
      description='Day of the loss, yyyy-MM-dd'
    )
    public String checkedDate = '';
    @InvocableVariable(
      label='Checked Place'
      description='The place that would be saved'
    )
    public String checkedPlace = '';
    @InvocableVariable(
      label='Checked Story'
      description='The description that would be saved'
    )
    public String checkedStory = '';
    @InvocableVariable(label='Checked Hurt' description='Yes, No or Not Known')
    public String checkedHurt = '';
    @InvocableVariable(
      label='Checked Danger'
      description='yes if someone may be in danger now, or blank'
    )
    public String checkedDanger = '';
    @InvocableVariable(
      label='Checked Reference'
      description='The reference that would be saved, or blank'
    )
    public String checkedReference = '';
    @InvocableVariable(
      label='Is Urgent'
      description='Whether the claim would be marked urgent for a person'
    )
    public Boolean isUrgent = false;
    @InvocableVariable(
      label='Is Success'
      description='Whether the report passed every check'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when it was not'
    )
    public String errorMessage = '';
  }

  /**
   * Checks first reports.
   * @param requests One entry per report
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='CI Check Claim'
    description='Check a first report of a loss for the verified contact, without saving it'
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
      List<CI_ClaimChecker.Proposal> proposals = CI_ClaimChecker.check(reports);
      for (Integer i = 0; i < results.size(); i++) {
        fill(results[i], proposals[i], requests[i].inDanger);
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
    CI_ClaimChecker.Proposal proposal,
    String inDanger
  ) {
    result.errorMessage = proposal.errorMessage;
    if (proposal.claim == null) {
      return;
    }
    result.isSuccess = true;
    result.summary = proposal.summary;
    result.checkedPolicy = proposal.policyNumber;
    result.checkedType = proposal.claim.Loss_Type__c;
    result.checkedDate = String.valueOf(proposal.claim.Loss_Date__c);
    result.checkedPlace = proposal.claim.Loss_Location__c;
    result.checkedStory = proposal.claim.What_Happened__c;
    result.checkedHurt = proposal.claim.Someone_Hurt__c;
    result.checkedDanger = CI_ClaimChecker.isYes(inDanger) ? 'yes' : '';
    result.checkedReference = proposal.claim.Outside_Reference__c;
    result.isUrgent = proposal.claim.Urgent__c;
  }
}
