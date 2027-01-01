/**
 * Backs Warranty_Registration action get_today: target "apex://WP_GetToday".
 * Tells the agent today's date, so words such as "yesterday" become the right day.
 */
public with sharing class WP_GetToday {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Day Format'
      description='Date pattern for the words, such as EEEE d MMMM yyyy'
      required=true
    )
    public String dayFormat;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Today'
      description='Today in words, followed by yyyy-MM-dd'
    )
    public String today = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, in words for the customer'
    )
    public String errorMessage = '';
  }

  /**
   * Get today in words and as a date.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='WP Get Today'
    description='Get today in words and as a date'
  )
  public static List<Result> execute(List<Request> requests) {
    Datetime noon = Datetime.newInstance(
      Date.today(),
      Time.newInstance(12, 0, 0, 0)
    );
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      String dayFormat = request.dayFormat == 'EEEE d MMMM yyyy'
        ? request.dayFormat
        : 'd MMMM yyyy';
      result.today =
        noon.format(dayFormat) +
        ' (' +
        noon.format('yyyy-MM-dd') +
        ')';
      result.isSuccess = true;
      results.add(result);
    }
    return results;
  }
}
