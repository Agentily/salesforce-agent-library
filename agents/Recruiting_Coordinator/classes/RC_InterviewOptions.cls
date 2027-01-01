/**
 * Backs Recruiting_Coordinator action get_interview_options: target "apex://RC_InterviewOptions".
 * Gives the dates and rules the agent needs to read what the user says.
 */
public with sharing class RC_InterviewOptions {
  private static final Integer DEFAULT_DAYS = 14;
  private static final Integer MAX_DAYS = 31;

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Days'
      description='How many coming dates to list: 1 to 31, or blank for 14'
    )
    public String days;
  }

  /** The answer to one request. */
  public class Result {
    @InvocableVariable(
      label='Options'
      description='Today, the coming dates, interview hours, default length and formats'
    )
    public String options = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the settings could be used'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Which setting is wrong'
    )
    public String errorMessage = '';
  }

  /**
   * Gives dates and rules.
   * @param requests How many dates are wanted
   * @return One result for each request
   */
  @InvocableMethod(
    label='RC Get Interview Options'
    description='Get today, the coming dates and the rules for interview times (read-only)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    String rules;
    String problem = '';
    try {
      rules =
        'Interview hours: ' +
        new RC_Calendar(new Set<Id>()).describeHours() +
        '.\nDefault length: ' +
        RC_Calendar.parseLength(null) +
        ' minutes.\nFormats: ' +
        listFormats() +
        '.';
    } catch (RC_Rules.RecruitingException setupProblem) {
      problem = setupProblem.getMessage();
    }
    for (Request request : requests) {
      Result result = new Result();
      result.errorMessage = problem;
      if (rules != null) {
        result.options = listDates(request.days) + '\n' + rules;
        result.isSuccess = true;
      }
      results.add(result);
    }
    return results;
  }

  private static String listDates(String days) {
    String digits = RC_Rules.tidy(days);
    Integer count = Pattern.matches('\\d{1,2}', digits)
      ? Math.min(MAX_DAYS, Math.max(1, Integer.valueOf(digits)))
      : DEFAULT_DAYS;
    Date today = RC_Rules.getToday();
    List<String> dates = new List<String>();
    for (Integer i = 0; i < count; i++) {
      dates.add(
        RC_Clock.formatDate(today.addDays(i)) +
          ' = ' +
          String.valueOf(today.addDays(i))
      );
    }
    return 'Today is ' +
      RC_Clock.formatDate(today) +
      '.\nDates: ' +
      String.join(dates, '; ');
  }

  private static String listFormats() {
    List<String> formats = new List<String>();
    for (
      Schema.PicklistEntry entry : RC_Interview__c.Format__c.getDescribe()
        .getPicklistValues()
    ) {
      formats.add(entry.getValue());
    }
    return String.join(formats, ', ');
  }
}
