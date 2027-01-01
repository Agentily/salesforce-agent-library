/**
 * Backs Partner_Deal_Registration action submit_deal: target "apex://DR_SubmitDeal".
 * Saves the deal that the partner confirmed. It never approves anything.
 */
public with sharing class DR_SubmitDeal {
  private static final String NOT_SAVED = 'Nothing was saved. ';
  @TestVisible
  private static final String CHANGED = 'The details are not the ones you agreed to. Please look at them again.';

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
    @InvocableVariable(
      label='Confirmed Summary'
      description='The exact text the partner agreed to, from Check Partner Deal'
    )
    public String confirmedSummary;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Reference'
      description='Reference of the new registration'
    )
    public String reference = '';
    @InvocableVariable(
      label='Outcome'
      description='No conflict found, or Needs review by the channel team. Nothing more is known.'
    )
    public String outcome = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the registration was saved'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why nothing was saved. Safe to show the partner.'
    )
    public String errorMessage = '';
  }

  /**
   * Saves a confirmed deal for the verified partner.
   * @param requests One deal. More are refused.
   * @return One result for each request
   */
  @InvocableMethod(
    label='Submit Partner Deal'
    description='Save the deal registration that the partner confirmed'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      result.errorMessage = NOT_SAVED + DR_CheckDeal.ONE_AT_A_TIME;
      results.add(result);
    }
    if (requests.size() == 1) {
      submit(requests[0], results[0]);
    }
    return results;
  }

  private static void submit(Request request, Result result) {
    Savepoint beforeSave = Database.setSavepoint();
    try {
      DR_Partners.Partner partner = DR_Partners.find(request.contactId);
      DR_Deal deal = toDeal(request);
      if (deal.summarize() != request.confirmedSummary) {
        throw new DR_Rules.RefusalException(CHANGED);
      }
      // The customer too, so that two partners can't both be told "no conflict".
      DR_ConflictGuard.lock(
        new Set<String>{
          partner.accountId,
          'name ' + deal.customerKey,
          'domain ' +
          (deal.customerDomain == null
            ? ''
            : DR_Domains.getRoot(deal.customerDomain))
        }
      );
      DR_Registrations.refuseDuplicate(partner, deal);
      DR_CheckLimit.register(partner, deal);
      save(deal.toRecord(partner), result);
    } catch (DR_Rules.RefusalException refusal) {
      result.errorMessage = NOT_SAVED + refusal.getMessage();
    } catch (Exception problem) {
      Database.rollback(beforeSave);
      DR_Rules.logProblem('DR_SubmitDeal', problem);
      result.errorMessage = NOT_SAVED + DR_Rules.UNAVAILABLE;
    }
  }

  private static void save(
    DR_Deal_Registration__c registration,
    Result result
  ) {
    Database.insert(registration, AccessLevel.USER_MODE);
    Boolean needsReview = DR_ConflictGuard.recordOutcome(registration.Id);
    result.reference = [
      SELECT Name
      FROM DR_Deal_Registration__c
      WHERE Id = :registration.Id
      WITH USER_MODE
      LIMIT 1
    ]
    .Name;
    result.outcome = needsReview ? DR_Rules.NEEDS_REVIEW : DR_Rules.NO_CONFLICT;
    result.isSuccess = true;
    result.errorMessage = '';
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
