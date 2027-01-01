/**
 * Works out a draft quote and words it for the seller. Saves nothing.
 */
public with sharing class QB_CheckQuote {
  public class Request {
    @InvocableVariable(
      label='Deal'
      description='Name, account name or Id of an open opportunity'
      required=true
    )
    public String deal;
    @InvocableVariable(
      label='Lines'
      description='Products as: 2 x Lamp; 3 x Chair @ 5%. Or: deal products'
      required=true
    )
    public String lines;
    @InvocableVariable(
      label='Valid Days'
      description='Whole number of days the quote is valid, or blank for the default'
    )
    public String validDays;
  }

  /** Texts start blank: a null breaks the agent script when it joins texts. */
  public class Result {
    @InvocableVariable(
      label='Proposal'
      description='The quote, worded for the seller to agree to'
    )
    public String proposal = '';
    @InvocableVariable(label='Deal Id' description='Id of the opportunity')
    public String dealId = '';
    @InvocableVariable(
      label='Deal Label'
      description='Name and account of the opportunity'
    )
    public String dealLabel = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not, in plain words'
    )
    public String errorMessage = '';
  }

  /**
   * Work out a draft quote. Saves nothing.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Check Quote'
    description='Work out a draft quote. Saves nothing.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      result.isSuccess = false;
      try {
        QB_Draft draft = new QB_Draft(
          request.deal,
          request.lines,
          request.validDays
        );
        result.proposal = draft.summarize();
        result.dealId = draft.getDealId();
        result.dealLabel = draft.getDealLabel();
        result.isSuccess = true;
        result.errorMessage = '';
      } catch (QB_Deals.QuoteException refusal) {
        result.errorMessage = refusal.getMessage();
      } catch (Exception e) {
        // Never surface internal errors in the conversation.
        System.debug(LoggingLevel.ERROR, 'QB_CheckQuote: ' + e.getMessage());
        result.errorMessage = QB_Deals.TRY_LATER;
      }
      results.add(result);
    }
    return results;
  }
}
