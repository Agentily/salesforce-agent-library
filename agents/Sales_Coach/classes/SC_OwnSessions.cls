/**
 * Reads the signed-in seller's own saved practice sessions. The owner filter is
 * deliberate: someone who can see more records still gets only their own.
 */
public with sharing class SC_OwnSessions {
  public static final Integer MAX_SESSIONS = 50;

  /**
   * Gets the seller's newest sessions.
   * @return at most 50 sessions, newest first
   */
  public static List<SC_Practice_Session__c> getRecent() {
    try {
      return [
        SELECT
          Name,
          Scenario__c,
          Scenario_Key__c,
          Practised_On__c,
          Shown_Count__c,
          Partly_Shown_Count__c,
          Not_Shown_Count__c,
          Levels__c,
          Feedback__c
        FROM SC_Practice_Session__c
        WHERE OwnerId = :UserInfo.getUserId()
        WITH USER_MODE
        ORDER BY Practised_On__c DESC, CreatedDate DESC, Name DESC
        LIMIT :MAX_SESSIONS
      ];
    } catch (QueryException e) {
      throw new SC_Playbook.PracticeException(SC_Playbook.NO_ACCESS);
    }
  }

  /**
   * Finds which practice calls the seller has already saved.
   * @param saveKeys keys of the practice calls
   * @return the keys that have a saved session
   */
  public static Set<String> getSavedKeys(Set<String> saveKeys) {
    Set<String> savedKeys = new Set<String>();
    try {
      for (SC_Practice_Session__c session : [
        SELECT Save_Key__c
        FROM SC_Practice_Session__c
        WHERE OwnerId = :UserInfo.getUserId() AND Save_Key__c IN :saveKeys
        WITH USER_MODE
        LIMIT 2000
      ]) {
        savedKeys.add(session.Save_Key__c);
      }
    } catch (QueryException e) {
      throw new SC_Playbook.PracticeException(SC_Playbook.NO_ACCESS);
    }
    return savedKeys;
  }

  /**
   * Writes a date the same way everywhere.
   * @param day the date
   * @return for example 5 Mar 2026
   */
  public static String formatDay(Date day) {
    return day == null
      ? 'no date'
      : Datetime.newInstanceGmt(day, Time.newInstance(0, 0, 0, 0))
          .formatGmt('d MMM yyyy');
  }
}
