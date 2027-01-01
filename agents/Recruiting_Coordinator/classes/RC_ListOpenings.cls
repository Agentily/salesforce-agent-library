/**
 * Backs Recruiting_Coordinator action list_openings: target "apex://RC_ListOpenings".
 * Lists job openings with the number of applications in each open stage. Read-only.
 */
public with sharing class RC_ListOpenings {
  private static final Integer LISTED = 25;
  private static final Integer MAX_ROWS = 2000;
  private static final String DEFAULT_STATUS = 'Open';

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Status'
      description='Open, On Hold or Closed. Blank for Open.'
    )
    public String status;
  }

  /** The answer to one request. */
  public class Result {
    @InvocableVariable(
      label='Openings'
      description='The job openings, ready to show'
    )
    public String openings = '';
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
   * Lists openings.
   * @param requests Which openings are wanted
   * @return One result for each request
   */
  @InvocableMethod(
    label='RC List Openings'
    description='List job openings with their facts and the number of open applications (read-only)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<RC_Job_Opening__c> openings;
    Map<Id, List<String>> countsByOpening;
    try {
      openings = [
        SELECT
          Name,
          Status__c,
          Location__c,
          Work_Arrangement__c,
          Employment_Type__c,
          Closing_Date__c,
          Hiring_Manager__r.Name
        FROM RC_Job_Opening__c
        WITH USER_MODE
        ORDER BY Closing_Date__c ASC NULLS LAST, Name
        LIMIT :MAX_ROWS
      ];
      countsByOpening = countApplications();
    } catch (QueryException noAccess) {
      openings = null;
    }
    for (Request request : requests) {
      Result result = new Result();
      if (openings == null) {
        result.errorMessage = RC_Rules.UNAVAILABLE;
      } else {
        fill(result, request.status, openings, countsByOpening);
      }
      results.add(result);
    }
    return results;
  }

  private static void fill(
    Result result,
    String status,
    List<RC_Job_Opening__c> openings,
    Map<Id, List<String>> countsByOpening
  ) {
    String wanted = RC_Rules.tidy(status);
    wanted = wanted == '' ? DEFAULT_STATUS : wanted;
    if (
      !new Set<String>{ 'open', 'on hold', 'closed' }
        .contains(wanted.toLowerCase())
    ) {
      result.errorMessage = 'Openings can be Open, On Hold or Closed.';
      return;
    }
    List<String> lines = new List<String>();
    Integer total = 0;
    for (RC_Job_Opening__c item : openings) {
      if (!item.Status__c.equalsIgnoreCase(wanted)) {
        continue;
      }
      total++;
      if (total <= LISTED) {
        lines.add(describe(item, countsByOpening.get(item.Id)));
      }
    }
    List<String> allLines = new List<String>{
      'Job openings with status ' +
      wanted +
      ', among those you can see: ' +
      total +
      '.'
    };
    allLines.addAll(lines);
    if (total > LISTED) {
      allLines.add(
        'Only the first ' + LISTED + ' are listed, by closing date.'
      );
    }
    result.openings = String.join(allLines, '\n');
    result.isSuccess = true;
  }

  private static String describe(RC_Job_Opening__c item, List<String> counts) {
    return '- ' +
      item.Name +
      '. Location: ' +
      (item.Location__c ?? 'not recorded') +
      '. Work arrangement: ' +
      (item.Work_Arrangement__c ?? 'not recorded') +
      '. Employment type: ' +
      (item.Employment_Type__c ?? 'not recorded') +
      '. Closing date: ' +
      RC_Rules.formatDate(item.Closing_Date__c) +
      '. Hiring manager: ' +
      (item.Hiring_Manager__r.Name ?? 'not recorded') +
      '. Open applications: ' +
      (counts == null ? 'none' : String.join(counts, ', ')) +
      '.';
  }

  private static Map<Id, List<String>> countApplications() {
    Map<Id, List<String>> countsByOpening = new Map<Id, List<String>>();
    for (AggregateResult row : [
      SELECT Job_Opening__c opening, Stage__c stage, COUNT(Id) total
      FROM RC_Application__c
      WHERE Stage__c IN :RC_Rules.OPEN_STAGES
      WITH USER_MODE
      GROUP BY Job_Opening__c, Stage__c
      ORDER BY Job_Opening__c, Stage__c
      LIMIT :MAX_ROWS
    ]) {
      Id openingId = (Id) row.get('opening');
      if (!countsByOpening.containsKey(openingId)) {
        countsByOpening.put(openingId, new List<String>());
      }
      countsByOpening.get(openingId)
        .add(row.get('stage') + ' ' + row.get('total'));
    }
    return countsByOpening;
  }
}
