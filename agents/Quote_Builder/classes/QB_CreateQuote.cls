/**
 * Saves a draft quote. The only write in this agent. It works the quote out again with the deal
 * locked, and saves it only if the result is the same text the seller agreed to.
 */
public with sharing class QB_CreateQuote {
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
    @InvocableVariable(
      label='Agreed Proposal'
      description='The exact text the seller agreed to'
      required=true
    )
    public String agreedProposal;
  }

  /** Texts start blank: a null breaks the agent script when it joins texts. */
  public class Result {
    @InvocableVariable(label='Confirmation' description='What was saved')
    public String confirmation = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not, in plain words'
    )
    public String errorMessage = '';
  }

  /**
   * Save a draft quote. Only after a clear yes.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Create Draft Quote'
    description='Save a draft quote. Only after a clear yes.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      result.isSuccess = false;
      try {
        lockDeal(QB_Deals.find(request.deal).Id);
        QB_Draft draft = new QB_Draft(
          request.deal,
          request.lines,
          request.validDays
        );
        if (draft.summarize() != request.agreedProposal) {
          throw new QB_Deals.QuoteException(
            'A price, product or rule has changed since you saw the quote. Please look at it again.'
          );
        }
        result.confirmation = draft.save();
        result.isSuccess = true;
        result.errorMessage = '';
      } catch (QB_Deals.QuoteException refusal) {
        result.errorMessage = refusal.getMessage();
      } catch (Exception e) {
        // Never surface internal errors in the conversation.
        System.debug(LoggingLevel.ERROR, 'QB_CreateQuote: ' + e.getMessage());
        result.errorMessage = QB_Deals.TRY_LATER;
      }
      results.add(result);
    }
    return results;
  }

  /** Makes a second save for the same deal wait, so it sees this one. */
  private static void lockDeal(Id dealId) {
    List<Opportunity> locked = [
      SELECT Id
      FROM Opportunity
      WHERE Id = :dealId
      WITH SYSTEM_MODE
      FOR UPDATE
    ];
    if (locked.isEmpty()) {
      throw new QB_Deals.QuoteException(
        'No open deal matching that was found.'
      );
    }
  }
}
