/** Called by DR_RegistrationTrigger. Dates an approval; the decision itself is always a person's. */
public with sharing class DR_ExpiryDates {
  /**
   * Sets the expiry date of registrations that were just approved without one.
   * @param registrations Trigger.new
   * @param oldRegistrations Trigger.oldMap, or null on insert
   */
  public static void setOnApproval(
    List<DR_Deal_Registration__c> registrations,
    Map<Id, DR_Deal_Registration__c> oldRegistrations
  ) {
    for (DR_Deal_Registration__c registration : registrations) {
      if (
        registration.Status__c == 'Approved' &&
        oldRegistrations?.get(registration.Id)?.Status__c != 'Approved' &&
        registration.Expiry_Date__c == null &&
        DR_Rules.getProtectionDays() != null
      ) {
        registration.Expiry_Date__c = Date.today()
          .addDays(DR_Rules.getProtectionDays());
      }
    }
  }
}
