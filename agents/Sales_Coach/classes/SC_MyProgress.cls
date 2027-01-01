/**
 * Backs the get_progress action. Shows the signed-in seller their own saved
 * sessions and progress by criterion. It cannot show anyone else's.
 */
public with sharing class SC_MyProgress {
  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Maximum Sessions'
      description='How many sessions to list at most, as a whole number'
      required=true
    )
    public String maxSessions;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Sessions'
      description='The seller\'s own saved sessions, newest first'
    )
    public String sessions = '';
    @InvocableVariable(
      label='Progress'
      description='Progress by criterion, already counted'
    )
    public String progress = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether there are saved sessions'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why there is nothing to show'
    )
    public String errorMessage = '';
  }

  private class Progress {
    private String label;
    // Newest first.
    private List<String> levels = new List<String>();
  }

  /**
   * Gets the seller's own progress.
   * @param requests how many sessions to list
   * @return one result per request, in the same order
   */
  @InvocableMethod(
    label='SC My Progress'
    description='Show the signed-in seller their own practice sessions and progress'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<SC_Practice_Session__c> sessions = new List<SC_Practice_Session__c>();
    String errorMessage = '';
    try {
      sessions = SC_OwnSessions.getRecent();
      if (sessions.isEmpty()) {
        errorMessage = 'You have no saved practice sessions yet.';
      }
    } catch (SC_Playbook.PracticeException e) {
      errorMessage = e.getMessage();
    }
    for (Request request : requests) {
      Result result = new Result();
      result.errorMessage = errorMessage;
      if (errorMessage == '') {
        result.sessions = describeSessions(
          sessions,
          toLimit(request.maxSessions)
        );
        result.progress = describeProgress(sessions);
        result.isSuccess = true;
      }
      results.add(result);
    }
    return results;
  }

  private static Integer toLimit(String value) {
    return String.isNotBlank(value) &&
      Pattern.matches('[1-9]\\d?', value.trim())
      ? Integer.valueOf(value.trim())
      : 10;
  }

  private static String describeSessions(
    List<SC_Practice_Session__c> sessions,
    Integer maximum
  ) {
    List<String> lines = new List<String>();
    for (SC_Practice_Session__c session : sessions) {
      if (lines.size() == maximum) {
        break;
      }
      lines.add(
        '- ' +
          SC_OwnSessions.formatDay(session.Practised_On__c) +
          ', ' +
          session.Scenario__c +
          ': shown ' +
          toCount(session.Shown_Count__c) +
          ', partly shown ' +
          toCount(session.Partly_Shown_Count__c) +
          ', not shown ' +
          toCount(session.Not_Shown_Count__c) +
          '.' +
          (String.isBlank(session.Feedback__c)
            ? ''
            : ' ' + session.Feedback__c.normalizeSpace())
      );
    }
    return String.join(lines, '\n');
  }

  private static String describeProgress(
    List<SC_Practice_Session__c> sessions
  ) {
    Map<String, Progress> byCriterion = new Map<String, Progress>();
    for (SC_Practice_Session__c session : sessions) {
      for (String line : SC_Playbook.splitLines(session.Levels__c)) {
        List<String> parts = SC_SessionBuilder.splitLevel(line);
        if (!parts.isEmpty()) {
          if (!byCriterion.containsKey(parts[0])) {
            byCriterion.put(parts[0], new Progress());
            byCriterion.get(parts[0]).label = parts[1];
          }
          byCriterion.get(parts[0]).levels.add(parts[2]);
        }
      }
    }
    List<String> lines = new List<String>{
      'Based on your latest ' +
      sessions.size() +
      ' saved session' +
      (sessions.size() == 1 ? '' : 's') +
      (sessions.size() == SC_OwnSessions.MAX_SESSIONS
        ? ' (the maximum read).'
        : '.')
    };
    for (Progress progress : byCriterion.values()) {
      lines.add(describeCriterion(progress));
    }
    return String.join(lines, '\n');
  }

  private static String describeCriterion(Progress progress) {
    Integer shown = 0;
    for (String level : progress.levels) {
      shown += level == SC_Assessment.SHOWN ? 1 : 0;
    }
    Integer total = progress.levels.size();
    return '- ' +
      progress.label +
      ': shown in ' +
      shown +
      ' of ' +
      total +
      '. Latest: ' +
      progress.levels[0].toLowerCase() +
      '.' +
      (total == 1
        ? ''
        : ' First: ' + progress.levels[total - 1].toLowerCase() + '.');
  }

  private static String toCount(Decimal value) {
    return String.valueOf((value ?? 0).intValue());
  }
}
