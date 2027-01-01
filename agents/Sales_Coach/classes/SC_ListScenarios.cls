/**
 * Backs the list_scenarios action. Lists the practice scenarios in path order
 * and suggests the next one from the seller's own saved sessions.
 */
public with sharing class SC_ListScenarios {
  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Maximum Scenarios'
      description='How many scenarios to list at most, as a whole number'
      required=true
    )
    public String maxScenarios;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Scenario List'
      description='Scenarios in path order, with their keys'
    )
    public String scenarioList = '';
    @InvocableVariable(
      label='Suggestion'
      description='The scenario to practise next, and why'
    )
    public String suggestion = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether any scenario is available'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why no scenario is available'
    )
    public String errorMessage = '';
  }

  /**
   * Lists scenarios and suggests the next one.
   * @param requests how many scenarios to list
   * @return one result per request, in the same order
   */
  @InvocableMethod(
    label='SC List Scenarios'
    description='List the practice scenarios and suggest which to practise next'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    String errorMessage = '';
    List<SC_Scenario__mdt> scenarios = new List<SC_Scenario__mdt>();
    Map<String, SC_Practice_Session__c> latestByScenario = new Map<String, SC_Practice_Session__c>();
    try {
      scenarios = SC_Playbook.getScenarios();
      latestByScenario = getLatestByScenario();
      if (scenarios.isEmpty()) {
        errorMessage = 'No practice scenarios are set up yet. Ask your administrator to add them.';
      }
    } catch (SC_Playbook.PracticeException e) {
      errorMessage = e.getMessage();
    }
    for (Request request : requests) {
      Result result = new Result();
      result.errorMessage = errorMessage;
      if (errorMessage == '') {
        result.scenarioList = describe(
          scenarios,
          latestByScenario,
          toLimit(request.maxScenarios)
        );
        result.suggestion = suggest(scenarios, latestByScenario);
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
      : 20;
  }

  private static Map<String, SC_Practice_Session__c> getLatestByScenario() {
    Map<String, SC_Practice_Session__c> latest = new Map<String, SC_Practice_Session__c>();
    // Newest first, so the first one seen for a scenario is its latest.
    for (SC_Practice_Session__c session : SC_OwnSessions.getRecent()) {
      String key = session.Scenario_Key__c.toLowerCase();
      if (!latest.containsKey(key)) {
        latest.put(key, session);
      }
    }
    return latest;
  }

  private static String describe(
    List<SC_Scenario__mdt> scenarios,
    Map<String, SC_Practice_Session__c> latestByScenario,
    Integer maximum
  ) {
    List<String> lines = new List<String>();
    for (SC_Scenario__mdt scenario : scenarios) {
      if (lines.size() == maximum) {
        break;
      }
      SC_Practice_Session__c latest = latestByScenario.get(
        scenario.DeveloperName.toLowerCase()
      );
      lines.add(
        (lines.size() + 1) +
          '. ' +
          scenario.MasterLabel +
          ' [key: ' +
          scenario.DeveloperName +
          ']: ' +
          scenario.Summary__c +
          (scenario.Sample__c ? ' (fictional sample)' : '') +
          (latest == null
            ? ' No saved session.'
            : ' Last saved session: ' +
              SC_OwnSessions.formatDay(latest.Practised_On__c) +
              '.')
      );
    }
    return String.join(lines, '\n');
  }

  /** First scenario without a saved session, else the weakest latest session. */
  private static String suggest(
    List<SC_Scenario__mdt> scenarios,
    Map<String, SC_Practice_Session__c> latestByScenario
  ) {
    SC_Scenario__mdt weakest;
    Decimal weakestScore;
    for (SC_Scenario__mdt scenario : scenarios) {
      SC_Practice_Session__c latest = latestByScenario.get(
        scenario.DeveloperName.toLowerCase()
      );
      if (latest == null) {
        return name(scenario) +
          ', because it is the first one in the path that you have no saved session for.';
      }
      Decimal score = getGapShare(latest);
      if (weakestScore == null || score > weakestScore) {
        weakest = scenario;
        weakestScore = score;
      }
    }
    return name(weakest) +
      (weakestScore == 0
        ? ', to start the path again. You have a saved session for every scenario, and your latest ones showed every criterion.'
        : ', because you have a saved session for every scenario and your latest one here had the most left to show.');
  }

  /** Share of criteria not fully shown: partly shown counts for half. */
  private static Decimal getGapShare(SC_Practice_Session__c session) {
    Decimal shown = session.Shown_Count__c ?? 0;
    Decimal partly = session.Partly_Shown_Count__c ?? 0;
    Decimal missing = session.Not_Shown_Count__c ?? 0;
    Decimal total = shown + partly + missing;
    return total == 0 ? 1 : (missing + partly / 2) / total;
  }

  private static String name(SC_Scenario__mdt scenario) {
    return scenario.MasterLabel + ' [key: ' + scenario.DeveloperName + ']';
  }
}
