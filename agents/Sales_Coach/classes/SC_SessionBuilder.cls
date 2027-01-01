/**
 * Builds the session record for an assessed practice call, and the text that
 * tells the seller exactly what will be saved and who could see it. Used before
 * the question and again at save time, so both follow the same rules.
 */
public with sharing class SC_SessionBuilder {
  public static final String LEVELS_ONLY = 'levels';
  public static final String WHO_CAN_SEE = 'Who could see it: the record is private and you own it. Administrators can see it, and so can anyone your company gives access, which can include people above you in the role hierarchy.';
  private static final String FULL = 'full';
  private static final String SEPARATOR = ' | ';

  /** A record that is ready to save, and its description. */
  public class Draft {
    public SC_Practice_Session__c record;
    public String proposal;
  }

  /**
   * Checks an assessed call and builds its record.
   * @param practice the assessed call
   * @return the record, not saved, and the text to confirm
   */
  public static Draft build(SC_PracticeRecord practice) {
    SC_Scenario__mdt scenario = SC_Playbook.getScenario(practice.scenarioKey);
    String practiceId = practice.practiceId?.trim();
    if (
      String.isBlank(practiceId) ||
      !Pattern.matches('[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}', practiceId)
    ) {
      throw new SC_Playbook.PracticeException(
        'There is no finished practice call to save.'
      );
    }
    String scope = practice.saveScope?.trim()?.toLowerCase();
    if (scope != FULL && scope != LEVELS_ONLY) {
      throw new SC_Playbook.PracticeException(
        'Choose to save the levels with the feedback, or the levels only.'
      );
    }
    SC_Assessment.Outcome outcome = SC_Assessment.evaluate(
      practice.transcript,
      practice.ratings,
      practice.strength,
      practice.nextStep,
      null
    );
    Draft draft = new Draft();
    draft.record = new SC_Practice_Session__c(
      Scenario__c = scenario.MasterLabel,
      Scenario_Key__c = scenario.DeveloperName,
      Practised_On__c = Date.today(),
      Shown_Count__c = outcome.count(SC_Assessment.SHOWN),
      Partly_Shown_Count__c = outcome.count(SC_Assessment.PARTLY_SHOWN),
      Not_Shown_Count__c = outcome.count(SC_Assessment.NOT_SHOWN),
      Levels__c = String.join(getLevels(outcome), '\n'),
      Feedback__c = scope == FULL ? getFeedback(outcome) : null,
      Save_Key__c = practiceId
    );
    draft.proposal = describe(draft.record);
    return draft;
  }

  /**
   * Splits one line of Levels__c.
   * @param line key, name and level
   * @return the three parts, or an empty list if the line was changed by hand
   */
  public static List<String> splitLevel(String line) {
    List<String> parts = line.split(Pattern.quote(SEPARATOR));
    return parts.size() == 3 ? parts : new List<String>();
  }

  private static List<String> getLevels(SC_Assessment.Outcome outcome) {
    List<String> lines = new List<String>();
    List<SC_Criterion__mdt> criteria = SC_Playbook.getCriteria();
    for (Integer i = 0; i < criteria.size(); i++) {
      lines.add(
        criteria[i].DeveloperName +
          SEPARATOR +
          criteria[i].MasterLabel.replace('|', '/') +
          SEPARATOR +
          outcome.ratings[i].level
      );
    }
    return lines;
  }

  private static String getFeedback(SC_Assessment.Outcome outcome) {
    List<String> lines = new List<String>{
      'AI practice feedback, not a performance review.'
    };
    if (outcome.strength != 'none') {
      lines.add('Went well: ' + outcome.strength);
    }
    if (outcome.nextStep != 'none') {
      lines.add('Try next time: ' + outcome.nextStep);
    }
    return String.join(lines, '\n');
  }

  private static String describe(SC_Practice_Session__c record) {
    List<String> levels = new List<String>();
    for (String line : record.Levels__c.split('\n')) {
      List<String> parts = splitLevel(line);
      levels.add(parts[1] + ': ' + parts[2]);
    }
    return String.join(
      new List<String>{
        'Scenario: ' + record.Scenario__c,
        'Date: ' + SC_OwnSessions.formatDay(record.Practised_On__c),
        'Levels: ' + String.join(levels, '; '),
        'Written feedback: ' +
        (record.Feedback__c == null
          ? 'not included'
          : record.Feedback__c.replace('\n', ' ')),
        'Not saved with it: the call itself and the quotes.',
        WHO_CAN_SEE
      },
      '\n'
    );
  }
}
