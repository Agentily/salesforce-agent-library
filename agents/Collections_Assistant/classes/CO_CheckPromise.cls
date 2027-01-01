/**
 * Backs Collections_Assistant action check_promise: target "apex://CO_CheckPromise".
 * Checks a promise to pay and writes the text to confirm. Saves nothing.
 */
public with sharing class CO_CheckPromise {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Account'
      description='Account name or record Id'
      required=true
    )
    public String accountRef;
    @InvocableVariable(
      label='Amount'
      description='Promised amount as a plain number, for example 1250.50'
      required=true
    )
    public String amount;
    @InvocableVariable(
      label='Currency Code'
      description='Three-letter currency code, or blank if the user named none'
    )
    public String currencyCode;
    @InvocableVariable(
      label='Promise Date'
      description='Day by which the customer will pay, yyyy-MM-dd'
      required=true
    )
    public String promiseDate;
  }

  /** The checked promise, or why it can't be logged. */
  public class Result {
    @InvocableVariable(
      label='Account Id'
      description='Id of the account that was found'
    )
    public String accountId = '';
    @InvocableVariable(
      label='Checked Amount'
      description='Promised amount as a plain number'
    )
    public String checkedAmount = '';
    @InvocableVariable(
      label='Checked Date'
      description='Payment date, yyyy-MM-dd'
    )
    public String checkedDate = '';
    @InvocableVariable(
      label='Checked Currency'
      description='Currency code of the promise'
    )
    public String checkedCurrency = '';
    @InvocableVariable(
      label='Summary'
      description='The promise, exactly as the user must see it'
    )
    public String summary = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the promise passed every check'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the promise can\'t be logged'
    )
    public String errorMessage = '';
  }

  /**
   * Checks promises.
   * @param requests The promises to check
   * @return One result for each request
   */
  @InvocableMethod(
    label='CO Check Promise'
    description='Check a promise to pay against the open balance and the allowed dates, without saving it'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<CO_PromiseChecker.Order> orders = new List<CO_PromiseChecker.Order>();
    for (Request request : requests) {
      results.add(new Result());
      CO_PromiseChecker.Order item = new CO_PromiseChecker.Order();
      item.accountRef = request.accountRef;
      item.amount = request.amount;
      item.currencyCode = request.currencyCode;
      item.promiseDate = request.promiseDate;
      orders.add(item);
    }
    try {
      List<CO_PromiseChecker.Proposal> proposals = CO_PromiseChecker.check(
        orders
      );
      for (Integer i = 0; i < results.size(); i++) {
        results[i].isSuccess = proposals[i].errorMessage == '';
        results[i].errorMessage = proposals[i].errorMessage;
        results[i].summary = proposals[i].summary;
        results[i].accountId = proposals[i].accountId ?? '';
        results[i].checkedAmount = proposals[i].amount?.toPlainString() ?? '';
        results[i].checkedDate = proposals[i].promiseDate == null
          ? ''
          : String.valueOf(proposals[i].promiseDate);
        results[i].checkedCurrency = proposals[i].currencyCode ?? '';
      }
    } catch (QueryException e) {
      for (Result result : results) {
        result.errorMessage = CO_Rules.UNAVAILABLE;
      }
    }
    return results;
  }
}
