/**
 * Reads what the organization sets up for IT_Help_Desk: approved answers and
 * contacts, both in custom metadata. Uses SOQL on purpose: getAll() and
 * getInstance() cut long text to 255 characters, which would lose steps.
 */
public with sharing class IT_Config {
  public static final String NO_IT_CONTACT = 'No IT contact is set up here. Use the usual way to reach your IT team.';
  public static final String NO_SECURITY_CONTACT = 'No security contact is set up here. Contact your IT or security team straight away, in the usual way.';

  @TestVisible
  private static List<IT_Answer__mdt> answers;
  @TestVisible
  private static IT_Setting__mdt setting;

  /**
   * Lists the approved answers that are switched on and have steps.
   * @return answers in topic order, or an empty list
   */
  public static List<IT_Answer__mdt> getAnswers() {
    if (answers == null) {
      answers = [
        SELECT DeveloperName, Topic__c, Symptoms__c, Steps__c, Active__c
        FROM IT_Answer__mdt
        WHERE Active__c = TRUE
        WITH USER_MODE
        ORDER BY Topic__c
        LIMIT 200
      ];
    }
    List<IT_Answer__mdt> usable = new List<IT_Answer__mdt>();
    for (IT_Answer__mdt answer : answers) {
      if (answer.Active__c && !getSteps(answer).isEmpty()) {
        usable.add(answer);
      }
    }
    return usable;
  }

  /**
   * Splits an answer into its steps, one per line.
   * @param answer the approved answer
   * @return the steps, without blank lines
   */
  public static List<String> getSteps(IT_Answer__mdt answer) {
    List<String> steps = new List<String>();
    if (String.isNotBlank(answer.Steps__c)) {
      for (String line : answer.Steps__c.split('\\r?\\n')) {
        if (String.isNotBlank(line)) {
          steps.add(line.trim());
        }
      }
    }
    return steps;
  }

  /**
   * Gets the Default settings record.
   * @return the settings, or an empty record if there is none
   */
  public static IT_Setting__mdt getSetting() {
    if (setting == null) {
      List<IT_Setting__mdt> found = [
        SELECT IT_Contact__c, Security_Contact__c, Queue_API_Name__c
        FROM IT_Setting__mdt
        WHERE DeveloperName = 'Default'
        WITH USER_MODE
        LIMIT 1
      ];
      setting = found.isEmpty() ? new IT_Setting__mdt() : found[0];
    }
    return setting;
  }

  /**
   * Gets the contact for ordinary IT matters.
   * @return the configured contact, or a sentence saying there is none
   */
  public static String getItContact() {
    String contact = getSetting().IT_Contact__c;
    return String.isBlank(contact) ? NO_IT_CONTACT : contact;
  }

  /**
   * Gets the contact for suspected security incidents.
   * @return the configured contact, or a sentence saying there is none
   */
  public static String getSecurityContact() {
    String contact = getSetting().Security_Contact__c;
    return String.isBlank(contact) ? NO_SECURITY_CONTACT : contact;
  }
}
