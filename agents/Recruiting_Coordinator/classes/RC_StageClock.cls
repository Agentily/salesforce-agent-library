/** Records the date on which an application reached its current stage. Used by RC_ApplicationTrigger. */
public with sharing class RC_StageClock {
  /**
   * Fills in Stage Changed On. Imported applications keep the date they come with.
   * @param applications New or changed applications
   * @param oldById The applications before the change, or null for new ones
   */
  public static void stamp(
    List<RC_Application__c> applications,
    Map<Id, RC_Application__c> oldById
  ) {
    for (RC_Application__c item : applications) {
      Boolean isMissing = item.Stage_Changed_On__c == null;
      Boolean hasMoved =
        oldById != null &&
        oldById.get(item.Id).Stage__c != item.Stage__c;
      if (isMissing || hasMoved) {
        item.Stage_Changed_On__c = RC_Rules.getToday();
      }
    }
  }
}
