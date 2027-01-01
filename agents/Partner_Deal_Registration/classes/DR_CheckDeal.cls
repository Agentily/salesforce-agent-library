/**
 * Backs Partner_Deal_Registration action check_deal: target "apex://DR_CheckDeal".
 * Checks a deal and returns the text to confirm. Saves only the count of checks.
 */
public with sharing class DR_CheckDeal {
  public static final String ONE_AT_A_TIME = 'Only one deal can be handled at a time.';

  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified Contact Id from the session, never from the partner'
    )
    public String contactId;
    @InvocableVariable(
      label='Customer Name'
      description='Name of the end customer'
    )
    public String customerName;
    @InvocableVariable(
      label='Customer Domain'
      description='Web domain of the end customer, or none'
    )
    public String customerDomain;
    @InvocableVariable(
      label='Product Interest'
      description='Products the customer is interested in'
    )
    public String productInterest;
    @InvocableVariable(
      label='Estimated Value'
      description='Number without a currency, for example 25000'
    )
    public String estimatedValue;
    @InvocableVariable(
      label='Currency Code'
      description='Three-letter currency code'
    )
    public String currencyCode;
    @InvocableVariable(
      label='Expected Close Date'
      description='Date as yyyy-MM-dd'
    )
    public String expectedCloseDate;
    @InvocableVariable(
      label='Description'
      description='Short description of the deal'
    )
    public String description;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Customer Name'
      description='Checked customer name'
    )
    public String customerName = '';
    @InvocableVariable(
      label='Customer Domain'
      description='Checked web domain, or none'
    )
    public String customerDomain = '';
    @InvocableVariable(
      label='Product Interest'
      description='Checked product interest'
    )
    public String productInterest = '';
    @InvocableVariable(label='Estimated Value' description='Checked value')
    public String estimatedValue = '';
    @InvocableVariable(
      label='Currency Code'
      description='Checked currency code'
    )
    public String currencyCode = '';
    @InvocableVariable(
      label='Expected Close Date'
      description='Checked date as yyyy-MM-dd'
    )
    public String expectedCloseDate = '';
    @InvocableVariable(label='Description' description='Checked description')
    public String description = '';
    @InvocableVariable(
      label='Summary'
      description='The deal exactly as it will be saved, for the partner to confirm'
    )
    public String summary = '';
    @InvocableVariable(
      label='Outcome'
      description='No conflict found, or Needs review by the channel team. Nothing more is known.'
    )
    public String outcome = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether this deal can be submitted'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why not. Safe to show the partner.'
    )
    public String errorMessage = '';
  }

  /**
   * Checks a deal for the verified partner.
   * @param requests One deal. More are refused, because each one counts against a daily limit.
   * @return One result for each request
   */
  @InvocableMethod(
    label='Check Partner Deal'
    description='Check a deal for the verified partner and return the text to confirm. Registers nothing.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      result.errorMessage = ONE_AT_A_TIME;
      results.add(result);
    }
    if (requests.size() == 1) {
      check(requests[0], results[0]);
    }
    return results;
  }

  private static void check(Request request, Result result) {
    try {
      DR_Partners.Partner partner = DR_Partners.find(request.contactId);
      DR_Deal deal = toDeal(request);
      DR_ConflictGuard.lock(new Set<String>{ partner.accountId });
      DR_Registrations.refuseDuplicate(partner, deal);
      DR_CheckLimit.register(partner, deal);
      Boolean needsReview = DR_ConflictGuard.needsReview(deal);
      result.outcome = needsReview
        ? DR_Rules.NEEDS_REVIEW
        : DR_Rules.NO_CONFLICT;
      fill(result, deal);
      result.isSuccess = true;
      result.errorMessage = '';
    } catch (DR_Rules.RefusalException refusal) {
      result.errorMessage = refusal.getMessage();
    } catch (Exception problem) {
      DR_Rules.logProblem('DR_CheckDeal', problem);
      result.errorMessage = DR_Rules.UNAVAILABLE;
    }
  }

  /** The checked values come back, so that the script saves exactly those. */
  private static void fill(Result result, DR_Deal deal) {
    result.customerName = deal.customerName;
    result.customerDomain = deal.customerDomain ?? 'none';
    result.productInterest = deal.productInterest;
    result.estimatedValue = deal.estimatedValue.toPlainString();
    result.currencyCode = deal.currencyCode;
    result.expectedCloseDate = String.valueOf(deal.expectedCloseDate);
    result.description = deal.description;
    result.summary = deal.summarize();
  }

  private static DR_Deal toDeal(Request request) {
    DR_Deal.Draft draft = new DR_Deal.Draft();
    draft.customerName = request.customerName;
    draft.customerDomain = request.customerDomain;
    draft.productInterest = request.productInterest;
    draft.estimatedValue = request.estimatedValue;
    draft.currencyCode = request.currencyCode;
    draft.expectedCloseDate = request.expectedCloseDate;
    draft.description = request.description;
    return new DR_Deal(draft);
  }
}
