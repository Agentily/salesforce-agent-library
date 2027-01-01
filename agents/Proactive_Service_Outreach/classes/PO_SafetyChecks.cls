/**
 * Finds outreach that other people prepared, so that nobody prepares it twice.
 *
 * `without sharing` + SYSTEM_MODE on purpose: outreach records are private, and a
 * colleague's draft must still stop a second one. It returns only Ids that the
 * caller passed in, never record details, and changes nothing. Callers must first
 * load the issue and the contacts in user mode.
 */
public without sharing class PO_SafetyChecks {
  private static final String SKIP_PREFIX = 'SKIP-';

  /**
   * Builds the key of a draft. Keys are unique in the database.
   * @param issueId The issue
   * @param contactId The customer
   * @return One key for each issue and customer
   */
  public static String getDraftKey(Id issueId, Id contactId) {
    return issueId + '-' + contactId;
  }

  /**
   * Builds the key of a note that a customer was skipped. It differs from the
   * draft key, so that a draft is possible once the reason is gone.
   * @param issueId The issue
   * @param contactId The customer
   * @return One key for each issue and customer
   */
  public static String getSkipKey(Id issueId, Id contactId) {
    return SKIP_PREFIX + getDraftKey(issueId, contactId);
  }

  /**
   * Finds keys that are already used.
   * @param keys Keys of issues and contacts the user can read
   * @return Those that an outreach record has
   */
  public static Set<String> getUsedKeys(Set<String> keys) {
    Set<String> usedKeys = new Set<String>();
    if (keys.isEmpty()) {
      return usedKeys;
    }
    for (PO_Outreach__c record : [
      SELECT Outreach_Key__c
      FROM PO_Outreach__c
      WHERE Outreach_Key__c IN :keys
      WITH SYSTEM_MODE
    ]) {
      usedKeys.add(record.Outreach_Key__c);
    }
    return usedKeys;
  }
}
