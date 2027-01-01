/**
 * Checks that must see every record, even those the user can't open.
 *
 * `without sharing` + SYSTEM_MODE on purpose: a dispute the user can't see must
 * still keep its invoice out of a reminder, and a draft or a save the user
 * can't see must still stop a second one. It returns only Ids that the caller
 * passed in, never record details, and changes nothing. Callers must first load
 * the invoices or accounts in user mode.
 */
public without sharing class CO_SafetyChecks {
  public static final String DRAFT_SUBJECT = 'Payment reminder draft: ';

  /**
   * Finds invoices in dispute.
   * @param invoiceIds Invoices the user can read
   * @return Those that a case which is not closed is linked to
   */
  public static Set<Id> getDisputedInvoiceIds(Set<Id> invoiceIds) {
    Set<Id> disputedIds = new Set<Id>();
    if (invoiceIds.isEmpty()) {
      return disputedIds;
    }
    for (Case dispute : [
      SELECT BL_Invoice__c
      FROM Case
      WHERE BL_Invoice__c IN :invoiceIds AND IsClosed = FALSE
      WITH SYSTEM_MODE
      LIMIT 10000
    ]) {
      disputedIds.add(dispute.BL_Invoice__c);
    }
    return disputedIds;
  }

  /**
   * Finds accounts whose last draft still waits for review.
   * @param accountIds Accounts the user can read
   * @return Those that already have a reminder draft which is not completed
   */
  public static Set<Id> getAccountIdsWithOpenDraft(Set<Id> accountIds) {
    Set<Id> foundIds = new Set<Id>();
    if (accountIds.isEmpty()) {
      return foundIds;
    }
    String subjectPattern = DRAFT_SUBJECT + '%';
    for (Task draft : [
      SELECT WhatId
      FROM Task
      WHERE
        WhatId IN :accountIds
        AND Subject LIKE :subjectPattern
        AND IsClosed = FALSE
      WITH SYSTEM_MODE
      LIMIT 10000
    ]) {
      foundIds.add(draft.WhatId);
    }
    return foundIds;
  }

  /**
   * Holds the accounts until the transaction ends, so that two saves at the
   * same moment can't both pass the duplicate check. Changes no field.
   * @param accountIds Accounts the user can read
   */
  public static void lockAccounts(Set<Id> accountIds) {
    if (accountIds.isEmpty()) {
      return;
    }
    // Always in the same order, so that two bulk saves can't block each other.
    List<Id> orderedIds = new List<Id>(accountIds);
    orderedIds.sort();
    List<Account> locked = [
      SELECT Id
      FROM Account
      WHERE Id IN :orderedIds
      WITH SYSTEM_MODE
      LIMIT 10000
      FOR UPDATE
    ];
    if (locked.size() < accountIds.size()) {
      throw new CO_Rules.CollectionsException('The account no longer exists.');
    }
  }
}
