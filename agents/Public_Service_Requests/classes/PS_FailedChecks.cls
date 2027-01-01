/**
 * Counts wrong tracking codes per request and per messaging session, and pauses
 * checks after too many. The counts are kept outside the case, so strangers cannot
 * change a case or fire its automation by guessing.
 */
public with sharing class PS_FailedChecks {
  private Map<String, PS_Guard__c> guards;
  private Set<String> changedKeys = new Set<String>();

  /**
   * Loads the counters for one batch.
   * @param guardKeys Case Ids and messaging session Ids
   */
  public PS_FailedChecks(Set<String> guardKeys) {
    guards = guardKeys.isEmpty()
      ? new Map<String, PS_Guard__c>()
      : PS_SystemAccess.getGuards(guardKeys);
  }

  /**
   * Tests for a pause.
   * @param guardKeys Keys of one check
   * @return Whether checks are paused for any of them
   */
  public Boolean isPaused(List<String> guardKeys) {
    for (String guardKey : guardKeys) {
      if (guards.get(guardKey)?.Paused_Until__c > PS_Rules.getNow()) {
        return true;
      }
    }
    return false;
  }

  /**
   * Counts one wrong try, and starts a pause when the limit is reached.
   * @param guardKeys Keys of one check
   */
  public void addFailure(List<String> guardKeys) {
    for (String guardKey : guardKeys) {
      PS_Guard__c guard = guards.get(guardKey) ??
        new PS_Guard__c(Guard_Key__c = guardKey, Failed_Checks__c = 0);
      guard.Failed_Checks__c = (guard.Failed_Checks__c ?? 0) + 1;
      if (guard.Failed_Checks__c >= PS_Rules.getFailedCheckLimit()) {
        guard.Failed_Checks__c = 0;
        guard.Paused_Until__c = PS_Rules.getPauseEnd();
      }
      guards.put(guardKey, guard);
      changedKeys.add(guardKey);
    }
  }

  /**
   * Starts counting again after a right code.
   * @param guardKey Case Id
   */
  public void clear(String guardKey) {
    if (guards.get(guardKey)?.Failed_Checks__c > 0) {
      guards.get(guardKey).Failed_Checks__c = 0;
      changedKeys.add(guardKey);
    }
  }

  /** Saves the counters that changed. */
  public void save() {
    List<PS_Guard__c> changed = new List<PS_Guard__c>();
    for (String guardKey : changedKeys) {
      changed.add(guards.get(guardKey));
    }
    if (!changed.isEmpty()) {
      PS_SystemAccess.saveGuards(changed);
    }
  }
}
