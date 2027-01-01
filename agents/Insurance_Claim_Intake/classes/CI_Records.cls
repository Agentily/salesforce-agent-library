/**
 * The only class that reads and saves policies and claims.
 *
 * `without sharing` + SYSTEM_MODE on purpose: the agent user has no access to
 * these objects at all. Instead, every read is limited to contact Ids that the
 * caller passes in, and the script passes only the contact who entered the
 * emailed code. Nothing here is callable by the agent directly.
 */
public without sharing class CI_Records {
  /**
   * Loads policies by policyholder.
   * @param contactIds Verified policyholders
   * @return Policies of each contact, latest start first. Every contact has a list
   */
  public static Map<Id, List<CI_Policy__c>> getPolicies(Set<Id> contactIds) {
    Map<Id, List<CI_Policy__c>> policiesByContact = new Map<Id, List<CI_Policy__c>>();
    for (Id contactId : contactIds) {
      policiesByContact.put(contactId, new List<CI_Policy__c>());
    }
    if (contactIds.isEmpty()) {
      return policiesByContact;
    }
    for (CI_Policy__c policy : [
      SELECT
        Name,
        Contact__c,
        Policy_Type__c,
        Insured_Item__c,
        Start_Date__c,
        End_Date__c
      FROM CI_Policy__c
      WHERE Contact__c IN :contactIds
      WITH SYSTEM_MODE
      ORDER BY Start_Date__c DESC, Name
      LIMIT 10000
    ]) {
      policiesByContact.get(policy.Contact__c).add(policy);
    }
    return policiesByContact;
  }

  /**
   * Loads the claims that the policyholders reported.
   * @param contactIds Verified policyholders
   * @return Claims of each contact, newest first. Every contact has a list
   */
  public static Map<Id, List<CI_Claim__c>> getClaims(Set<Id> contactIds) {
    Map<Id, List<CI_Claim__c>> claimsByContact = new Map<Id, List<CI_Claim__c>>();
    for (Id contactId : contactIds) {
      claimsByContact.put(contactId, new List<CI_Claim__c>());
    }
    if (contactIds.isEmpty()) {
      return claimsByContact;
    }
    for (CI_Claim__c claim : [
      SELECT
        Name,
        Contact__c,
        Policy__r.Name,
        Loss_Type__c,
        Loss_Date__c,
        Urgent__c,
        Status__c,
        CreatedDate
      FROM CI_Claim__c
      WHERE Contact__c IN :contactIds
      WITH SYSTEM_MODE
      ORDER BY CreatedDate DESC, Name DESC
      LIMIT 10000
    ]) {
      claimsByContact.get(claim.Contact__c).add(claim);
    }
    return claimsByContact;
  }

  /**
   * Finds claims that are already open or closed on the same policies and days.
   * @param policyIds Policies of the verified policyholders
   * @param lossDates Days being reported
   * @return The matching claims, whoever reported them
   */
  public static List<CI_Claim__c> getClaimsOn(
    Set<Id> policyIds,
    Set<Date> lossDates
  ) {
    if (policyIds.isEmpty() || lossDates.isEmpty()) {
      return new List<CI_Claim__c>();
    }
    return [
      SELECT Name, Contact__c, Policy__c, Loss_Type__c, Loss_Date__c
      FROM CI_Claim__c
      WHERE Policy__c IN :policyIds AND Loss_Date__c IN :lossDates
      WITH SYSTEM_MODE
      ORDER BY Name
      LIMIT 10000
    ];
  }

  /**
   * Holds the policies until the transaction ends, so that two chats can't both
   * pass the duplicate check at the same moment. Changes no field.
   * @param contactIds Verified policyholders
   */
  public static void lockPolicies(Set<Id> contactIds) {
    if (!contactIds.isEmpty()) {
      List<CI_Policy__c> locked = [
        SELECT Id
        FROM CI_Policy__c
        WHERE Contact__c IN :contactIds
        WITH SYSTEM_MODE
        LIMIT 10000
        FOR UPDATE
      ];
      locked.clear();
    }
  }

  /**
   * Saves checked claims, all or none, and gives them their numbers.
   * @param claims Claims that CI_ClaimChecker accepted
   * @return The number of each claim, by Id
   */
  public static Map<Id, String> openClaims(List<CI_Claim__c> claims) {
    Map<Id, String> numbersById = new Map<Id, String>();
    if (claims.isEmpty()) {
      return numbersById;
    }
    Database.insert(claims, true, AccessLevel.SYSTEM_MODE);
    for (CI_Claim__c claim : [
      SELECT Name
      FROM CI_Claim__c
      WHERE Id IN :claims
      WITH SYSTEM_MODE
    ]) {
      numbersById.put(claim.Id, claim.Name);
    }
    return numbersById;
  }
}
