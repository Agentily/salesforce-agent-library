/**
 * Backs Collections_Assistant action get_promise_options: target "apex://CO_PromiseOptions".
 * Gives the agent today's date, so that it can work out "next Friday".
 */
public with sharing class CO_PromiseOptions {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Separator'
      description='Text to put between the weekday and the date'
    )
    public String separator;
  }

  /** The dates. */
  public class Result {
    @InvocableVariable(
      label='Today'
      description='Weekday and date of today, yyyy-MM-dd, in the user\'s time zone'
    )
    public String today = '';
    @InvocableVariable(
      label='Latest Date'
      description='Latest promise date that can be logged, yyyy-MM-dd'
    )
    public String latestDate = '';
    @InvocableVariable(
      label='Is Success'
      description='Always true: nothing is read from records'
    )
    public Boolean isSuccess = true;
    @InvocableVariable(label='Error Message' description='Always blank')
    public String errorMessage = '';
  }

  /**
   * Gives the dates.
   * @param requests How to write the date
   * @return Today and the latest promise date, for each request
   */
  @InvocableMethod(
    label='CO Promise Options'
    description='Get today\'s date and the latest date a promise to pay can have'
  )
  public static List<Result> execute(List<Request> requests) {
    Date today = Date.today();
    String weekday = Datetime.newInstance(today, Time.newInstance(12, 0, 0, 0))
      .format('EEEE');
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      result.today =
        weekday +
        (request.separator ?? ' ') +
        String.valueOf(today);
      result.latestDate = String.valueOf(
        today.addDays(CO_PromiseChecker.MAX_DAYS_AHEAD)
      );
      results.add(result);
    }
    return results;
  }
}
