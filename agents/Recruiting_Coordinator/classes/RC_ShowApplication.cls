/**
 * Backs Recruiting_Coordinator action show_application: target "apex://RC_ShowApplication".
 * Shows the recorded facts of one application and its interviews. Read-only. Never shows
 * the email address.
 */
public with sharing class RC_ShowApplication {
  private static final Integer LISTED = 10;
  private static final Integer MAX_ROWS = 2000;

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Application'
      description='Candidate name, application number or record Id'
      required=true
    )
    public String application;
  }

  /** The answer to one request. */
  public class Result {
    @InvocableVariable(
      label='Detail'
      description='The facts of the application, ready to show'
    )
    public String detail = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether one application was found'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why there is nothing to show'
    )
    public String errorMessage = '';
  }

  /**
   * Shows applications.
   * @param requests Which applications are wanted
   * @return One result for each request
   */
  @InvocableMethod(
    label='RC Show Application'
    description='Show the recorded facts of one application and its interviews (read-only)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<String> references = new List<String>();
    for (Request request : requests) {
      results.add(new Result());
      references.add(request.application);
    }
    try {
      List<RC_Finder.Match> matches = RC_Finder.findApplications(references);
      Map<Id, List<String>> interviewsByApplication = loadInterviews(matches);
      for (Integer i = 0; i < matches.size(); i++) {
        if (matches[i].record == null) {
          results[i].errorMessage = matches[i].errorMessage;
        } else {
          results[i].detail = describe(
            (RC_Application__c) matches[i].record,
            interviewsByApplication.get(matches[i].record.Id)
          );
          results[i].isSuccess = true;
        }
      }
    } catch (QueryException noAccess) {
      for (Result result : results) {
        result.errorMessage = RC_Rules.UNAVAILABLE;
      }
    }
    return results;
  }

  private static Map<Id, List<String>> loadInterviews(
    List<RC_Finder.Match> matches
  ) {
    Map<Id, List<String>> linesByApplication = new Map<Id, List<String>>();
    for (RC_Finder.Match match : matches) {
      if (match.record != null) {
        linesByApplication.put(match.record.Id, new List<String>());
      }
    }
    if (linesByApplication.isEmpty()) {
      return linesByApplication;
    }
    for (RC_Interview__c item : [
      SELECT
        Name,
        Status__c,
        Start_Time__c,
        End_Time__c,
        Time_Zone__c,
        Format__c,
        Interviewer__r.Name,
        Application__c
      FROM RC_Interview__c
      WHERE Application__c IN :linesByApplication.keySet()
      WITH USER_MODE
      ORDER BY Start_Time__c DESC NULLS LAST, Name
      LIMIT :MAX_ROWS
    ]) {
      List<String> lines = linesByApplication.get(item.Application__c);
      if (lines.size() < LISTED) {
        lines.add(
          '- ' +
            item.Name +
            ', ' +
            item.Status__c +
            ': ' +
            RC_Rules.formatPeriod(
              item.Start_Time__c,
              item.End_Time__c,
              item.Time_Zone__c
            ) +
            ', interviewer ' +
            (item.Interviewer__r.Name ?? 'not recorded') +
            ', ' +
            (item.Format__c ?? 'format not recorded')
        );
      }
    }
    return linesByApplication;
  }

  private static String describe(
    RC_Application__c item,
    List<String> interviews
  ) {
    Date today = RC_Rules.getToday();
    List<String> lines = new List<String>{
      'Application: ' + item.Name,
      'Candidate: ' + item.Candidate_Name__c,
      'Opening: ' +
      item.Job_Opening__r.Name +
      ' (' +
      item.Job_Opening__r.Status__c +
      ')',
      'Received: ' + RC_Rules.formatDate(item.Received_On__c),
      'Stage: ' +
      item.Stage__c +
      ' since ' +
      RC_Rules.formatDate(item.Stage_Changed_On__c) +
      (item.Stage_Changed_On__c == null
        ? ''
        : ' (' +
          RC_Rules.formatDays(item.Stage_Changed_On__c.daysBetween(today)) +
          ')'),
      'Decision recorded by a person: ' + (item.Decision__c ?? 'none'),
      'Coordination notes: ' +
      (String.isBlank(item.Coordination_Notes__c)
        ? 'none'
        : item.Coordination_Notes__c),
      'Interviews, newest first: ' + (interviews.isEmpty() ? 'none' : '')
    };
    lines.addAll(interviews);
    return String.join(lines, '\n');
  }
}
