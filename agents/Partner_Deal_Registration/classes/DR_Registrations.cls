/** Reads the registrations of one partner, as the agent user, and words them for that partner. */
public with sharing class DR_Registrations {
  public static final Set<String> OPEN_STATUSES = new Set<String>{
    'Submitted',
    'Needs Review',
    'Approved'
  };
  private static final Set<String> DECIDED_STATUSES = new Set<String>{
    'Approved',
    'Declined',
    'Withdrawn'
  };
  private static final Integer MAX_ROWS = 2000;

  /**
   * Refuses a deal that this partner already has open.
   * @param partner Partner that asks
   * @param deal Deal to check
   */
  public static void refuseDuplicate(
    DR_Partners.Partner partner,
    DR_Deal deal
  ) {
    for (DR_Deal_Registration__c existing : [
      SELECT Name, Customer_Domain__c, Customer_Key__c
      FROM DR_Deal_Registration__c
      WHERE
        Partner_Account__c = :partner.accountId
        AND Status__c IN :OPEN_STATUSES
        AND (Expiry_Date__c = NULL
        OR Expiry_Date__c >= TODAY)
        AND Customer_Domain__c = :deal.customerDomain
      WITH USER_MODE
      ORDER BY CreatedDate DESC
      LIMIT :MAX_ROWS
    ]) {
      // Without a domain, the name is all there is to compare.
      if (
        deal.customerDomain != null ||
        existing.Customer_Key__c == deal.customerKey
      ) {
        throw new DR_Rules.RefusalException(
          'Your company already has an open registration for this customer: ' +
            existing.Name +
            '. A second one can\'t be registered.'
        );
      }
    }
  }

  /**
   * Reads the registrations of partners.
   * @param accountIds Partner companies
   * @return Newest first, by partner company
   */
  public static Map<Id, List<DR_Deal_Registration__c>> findByPartner(
    Set<Id> accountIds
  ) {
    Map<Id, List<DR_Deal_Registration__c>> registrations = new Map<Id, List<DR_Deal_Registration__c>>();
    for (Id accountId : accountIds) {
      registrations.put(accountId, new List<DR_Deal_Registration__c>());
    }
    if (accountIds.isEmpty()) {
      return registrations;
    }
    for (DR_Deal_Registration__c item : [
      SELECT
        Name,
        Partner_Account__c,
        Customer_Name__c,
        Customer_Domain__c,
        Status__c,
        Partner_Decision_Reason__c,
        Expiry_Date__c,
        CreatedDate
      FROM DR_Deal_Registration__c
      WHERE Partner_Account__c IN :accountIds
      WITH USER_MODE
      ORDER BY CreatedDate DESC, Name DESC
      LIMIT :MAX_ROWS
    ]) {
      registrations.get(item.Partner_Account__c).add(item);
    }
    return registrations;
  }

  /**
   * Describes one registration with the facts a partner may have.
   * @param item A registration of that partner
   * @return One paragraph of short lines
   */
  public static String describe(DR_Deal_Registration__c item) {
    List<String> lines = new List<String>{
      'Reference: ' + item.Name,
      'Customer: ' +
      DR_Rules.tidy(item.Customer_Name__c) +
      ' (' +
      (item.Customer_Domain__c == null
        ? 'no web domain'
        : DR_Domains.toReadable(item.Customer_Domain__c)) +
      ')',
      'Submitted: ' + DR_Rules.formatDate(item.CreatedDate.date()),
      'Status: ' + toPartnerStatus(item)
    };
    // A reason may be a half-finished draft until the decision is made.
    if (DECIDED_STATUSES.contains(item.Status__c)) {
      String reason = DR_Rules.tidy(item.Partner_Decision_Reason__c);
      lines.add('Decision reason: ' + (reason == '' ? 'not recorded' : reason));
    }
    if (item.Status__c == 'Approved' || item.Expiry_Date__c != null) {
      lines.add(
        'Expiry date: ' +
        (item.Expiry_Date__c == null
          ? 'not recorded'
          : DR_Rules.formatDate(item.Expiry_Date__c))
      );
    }
    return String.join(lines, '\n');
  }

  private static String toPartnerStatus(DR_Deal_Registration__c item) {
    switch on item.Status__c {
      when 'Submitted' {
        return 'Submitted, no decision yet';
      }
      when 'Needs Review' {
        return DR_Rules.NEEDS_REVIEW + ', no decision yet';
      }
      when 'Approved' {
        return item.Expiry_Date__c < Date.today()
          ? 'Expired (it was approved)'
          : 'Approved';
      }
      when else {
        return item.Status__c ?? 'not recorded';
      }
    }
  }
}
