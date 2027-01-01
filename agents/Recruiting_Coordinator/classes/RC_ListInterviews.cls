/**
 * Backs Recruiting_Coordinator action list_interviews: target "apex://RC_ListInterviews".
 * Lists scheduled interviews in the coming days, in time order. Read-only.
 */
public with sharing class RC_ListInterviews {
  private static final Integer LISTED = 25;
  private static final Integer MAX_ROWS = 2000;
  private static final Integer DEFAULT_DAYS = 14;
  private static final Integer MAX_DAYS = 60;

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Days Ahead'
      description='How many days ahead to look: 0 for today only, 60 at most. Blank for 14.'
    )
    public String daysAhead;
  }

  /** The answer to one request. */
  public class Result {
    @InvocableVariable(
      label='Interviews'
      description='The interviews, ready to show'
    )
    public String interviews = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the data was read'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the data could not be read'
    )
    public String errorMessage = '';
  }

  /**
   * Lists interviews.
   * @param requests How far ahead to look
   * @return One result for each request
   */
  @InvocableMethod(
    label='RC List Interviews'
    description='List scheduled interviews in the coming days (read-only)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<RC_Interview__c> interviews;
    Datetime lastMoment = RC_Rules.getNow().addDays(MAX_DAYS + 1);
    try {
      interviews = [
        SELECT
          Name,
          Start_Time__c,
          End_Time__c,
          Time_Zone__c,
          Format__c,
          Interviewer__r.Name,
          Application__r.Name,
          Application__r.Candidate_Name__c,
          Application__r.Job_Opening__r.Name
        FROM RC_Interview__c
        WHERE
          Status__c = :RC_Rules.SCHEDULED
          AND End_Time__c > :RC_Rules.getNow()
          AND Start_Time__c < :lastMoment
        WITH USER_MODE
        ORDER BY Start_Time__c, Name
        LIMIT :MAX_ROWS
      ];
    } catch (QueryException noAccess) {
      interviews = null;
    }
    for (Request request : requests) {
      Result result = new Result();
      if (interviews == null) {
        result.errorMessage = RC_Rules.UNAVAILABLE;
      } else {
        result.interviews = describeAll(interviews, request.daysAhead);
        result.isSuccess = true;
      }
      results.add(result);
    }
    return results;
  }

  private static String describeAll(
    List<RC_Interview__c> interviews,
    String daysAhead
  ) {
    String digits = RC_Rules.tidy(daysAhead);
    Integer days = Pattern.matches('\\d{1,3}', digits)
      ? Math.min(MAX_DAYS, Integer.valueOf(digits))
      : DEFAULT_DAYS;
    Date today = RC_Rules.getToday();
    Date lastDay = today.addDays(days);
    List<String> lines = new List<String>();
    Integer total = 0;
    for (RC_Interview__c item : interviews) {
      if (
        RC_Clock.toLocalDate(item.Start_Time__c, RC_Rules.getZone()) > lastDay
      ) {
        continue;
      }
      total++;
      if (total <= LISTED) {
        lines.add(
          '- ' +
            item.Name +
            ': ' +
            RC_Rules.formatPeriod(
              item.Start_Time__c,
              item.End_Time__c,
              item.Time_Zone__c
            ) +
            ', ' +
            item.Application__r.Candidate_Name__c +
            ' (' +
            item.Application__r.Name +
            '), ' +
            item.Application__r.Job_Opening__r.Name +
            ', interviewer ' +
            (item.Interviewer__r.Name ?? 'not recorded') +
            ', ' +
            (item.Format__c ?? 'format not recorded')
        );
      }
    }
    List<String> allLines = new List<String>{
      'Scheduled interviews from ' +
      RC_Clock.formatDate(today) +
      ' to ' +
      RC_Clock.formatDate(lastDay) +
      ', among those you can see: ' +
      total +
      '. In time order.'
    };
    allLines.addAll(lines);
    if (total > LISTED) {
      allLines.add('Only the first ' + LISTED + ' are listed.');
    }
    return String.join(allLines, '\n');
  }
}
