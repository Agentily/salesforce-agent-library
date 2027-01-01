/**
 * Reads the practice content a company sets up for Sales_Coach: scenarios,
 * playbook criteria and approved product facts, all in custom metadata. Uses
 * SOQL on purpose: getAll() and getInstance() cut long text to 255 characters.
 */
public with sharing class SC_Playbook {
  public static final String NO_ACCESS = 'You do not have access to the practice content. Ask your administrator for the Sales Coach Access permission set.';
  public static final String NO_SCENARIO = 'That scenario is not available. Choose one from the list.';
  public static final String NO_CRITERIA = 'No playbook criteria are set up, so no feedback can be given. Ask your administrator to add them.';
  public static final String SAMPLE_NOTICE = 'This is fictional sample content, not your company\'s own playbook.';

  /** A problem with a message that is safe to show to the seller. */
  public class PracticeException extends Exception {
  }

  // Each query also selects the field it sorts by: without it, custom metadata
  // comes back sorted by name.
  @TestVisible
  private static List<SC_Scenario__mdt> scenarios;
  @TestVisible
  private static List<SC_Criterion__mdt> criteria;
  @TestVisible
  private static List<SC_Product_Fact__mdt> facts;

  /**
   * Lists the active scenarios.
   * @return scenarios in the order in which they should be practised
   */
  public static List<SC_Scenario__mdt> getScenarios() {
    if (scenarios == null) {
      try {
        scenarios = [
          SELECT
            DeveloperName,
            MasterLabel,
            Path_Order__c,
            Summary__c,
            Seller_Goal__c,
            Buyer_Name__c,
            Buyer_Profile__c,
            Opening_Line__c,
            Objections__c,
            Sample__c
          FROM SC_Scenario__mdt
          WHERE Active__c = TRUE
          WITH USER_MODE
          ORDER BY Path_Order__c ASC NULLS LAST, DeveloperName ASC
          LIMIT 50
        ];
      } catch (QueryException e) {
        throw new PracticeException(NO_ACCESS);
      }
    }
    return scenarios;
  }

  /**
   * Finds one active scenario.
   * @param scenarioKey the developer name, or the title
   * @return the scenario
   */
  public static SC_Scenario__mdt getScenario(String scenarioKey) {
    String wanted = scenarioKey?.trim();
    if (String.isNotBlank(wanted)) {
      for (SC_Scenario__mdt scenario : getScenarios()) {
        if (
          wanted.equalsIgnoreCase(scenario.DeveloperName) ||
          wanted.equalsIgnoreCase(scenario.MasterLabel)
        ) {
          return scenario;
        }
      }
    }
    throw new PracticeException(NO_SCENARIO);
  }

  /**
   * Lists the active playbook criteria.
   * @return criteria in display order; never empty
   */
  public static List<SC_Criterion__mdt> getCriteria() {
    if (criteria == null) {
      try {
        criteria = [
          SELECT
            DeveloperName,
            MasterLabel,
            Good_Looks_Like__c,
            Display_Order__c,
            Sample__c
          FROM SC_Criterion__mdt
          WHERE Active__c = TRUE
          WITH USER_MODE
          ORDER BY Display_Order__c ASC NULLS LAST, DeveloperName ASC
          LIMIT 12
        ];
      } catch (QueryException e) {
        throw new PracticeException(NO_ACCESS);
      }
    }
    if (criteria.isEmpty()) {
      throw new PracticeException(NO_CRITERIA);
    }
    return criteria;
  }

  /**
   * Lists the approved product facts.
   * @return facts in display order, or an empty list
   */
  public static List<SC_Product_Fact__mdt> getFacts() {
    if (facts == null) {
      try {
        facts = [
          SELECT
            DeveloperName,
            MasterLabel,
            Fact__c,
            Display_Order__c,
            Sample__c
          FROM SC_Product_Fact__mdt
          WHERE Active__c = TRUE
          WITH USER_MODE
          ORDER BY Display_Order__c ASC NULLS LAST, DeveloperName ASC
          LIMIT 50
        ];
      } catch (QueryException e) {
        throw new PracticeException(NO_ACCESS);
      }
    }
    return facts;
  }

  /**
   * Splits long text into its lines.
   * @param text one entry per line
   * @return the entries, without blank lines
   */
  public static List<String> splitLines(String text) {
    List<String> lines = new List<String>();
    if (String.isNotBlank(text)) {
      for (String line : text.split('\\r?\\n')) {
        if (String.isNotBlank(line)) {
          lines.add(line.trim());
        }
      }
    }
    return lines;
  }
}
