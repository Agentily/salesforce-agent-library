/**
 * Backs Complaint_Handling action get_complaint_options: target "apex://CH_ComplaintOptions".
 * Gives the agent today's date and the values a complaint can have.
 */
public with sharing class CH_ComplaintOptions {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Separator'
      description='Text to put between the choices'
    )
    public String separator;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Today'
      description='Weekday and date of today, yyyy-MM-dd, in the user\'s time zone'
    )
    public String today = '';
    @InvocableVariable(
      label='Categories'
      description='Categories a complaint can have'
    )
    public String categories = '';
    @InvocableVariable(
      label='Channels'
      description='Ways a complaint can arrive'
    )
    public String channels = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, to tell the user'
    )
    public String errorMessage = '';
  }

  /**
   * Gives the choices.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='CH Complaint Options'
    description='Get today\'s date and the categories and channels that a complaint can have'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    Date today = Date.today();
    String weekday = Datetime.newInstance(today, Time.newInstance(12, 0, 0, 0))
      .format('EEEE');
    List<String> categories = CH_ComplaintChecker.getChoices(
      CH_Complaint__c.Category__c
    );
    List<String> channels = CH_ComplaintChecker.getChoices(
      CH_Complaint__c.Channel__c
    );
    for (Request request : requests) {
      String separator = String.isBlank(request.separator)
        ? ', '
        : request.separator;
      Result result = new Result();
      result.today = weekday + ' ' + String.valueOf(today);
      result.categories = String.join(categories, separator);
      result.channels = String.join(channels, separator);
      result.isSuccess = true;
      results.add(result);
    }
    return results;
  }
}
