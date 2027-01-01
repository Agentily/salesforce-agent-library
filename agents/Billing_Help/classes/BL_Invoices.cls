/**
 * Shared by the Billing_Help actions: the ONLY place that reads invoices.
 * To use another billing source, replace load() and keep its contact filter.
 *
 * `without sharing` + SYSTEM_MODE: the agent user has no access to invoices.
 * The Contact__c filter in load() is the access control. Do not remove it, and
 * always pass the contact Id from the verified session variable.
 */
public without sharing class BL_Invoices {
  public static final String NOT_FOUND = 'No invoice with that number was found on your account.';
  public static final Integer MAX_INVOICES = 200;

  /** Problem that is safe to show to a customer. */
  public class BillingException extends Exception {
  }

  /** All of this customer's invoices except drafts, newest first. */
  public static List<BL_Invoice__c> load(String contactId) {
    if (
      String.isBlank(contactId) ||
      !(contactId instanceof Id) ||
      ((Id) contactId).getSobjectType() != Contact.SObjectType
    ) {
      return new List<BL_Invoice__c>();
    }
    Id verifiedContact = (Id) contactId;
    String isoField = UserInfo.isMultiCurrencyOrganization()
      ? ', CurrencyIsoCode'
      : '';
    return Database.queryWithBinds(
      'SELECT Id, Name, Invoice_Date__c, Due_Date__c, Status__c, Total__c, ' +
        'Amount_Paid__c, Balance_Due__c' +
        isoField +
        ', (SELECT Id, Name, Charge_Type__c, Amount__c, Quantity__c, ' +
        'Unit_Price__c, Period_Start__c, Period_End__c, Explanation__c ' +
        'FROM Charges__r ORDER BY CreatedDate, Name LIMIT 50) ' +
        'FROM BL_Invoice__c ' +
        'WHERE Contact__c = :verifiedContact AND Status__c != \'Draft\' ' +
        'ORDER BY Invoice_Date__c DESC, CreatedDate DESC LIMIT ' +
        MAX_INVOICES,
      new Map<String, Object>{ 'verifiedContact' => verifiedContact },
      AccessLevel.SYSTEM_MODE
    );
  }

  /**
   * Position of the invoice the customer means, or -1. Accepts "latest", the
   * full number, or its last digits ("1001" for "INV-1001") if only one fits.
   */
  public static Integer find(List<BL_Invoice__c> invoices, String ref) {
    String wanted = ref == null ? '' : ref.trim().removeStart('#').trim();
    if (wanted == '' || invoices.isEmpty()) {
      return -1;
    }
    if (wanted.equalsIgnoreCase('latest')) {
      return 0;
    }
    Integer match = -1;
    Integer matches = 0;
    for (Integer i = 0; i < invoices.size(); i++) {
      String name = invoices[i].Name;
      if (name.equalsIgnoreCase(wanted)) {
        return i;
      }
      if (
        wanted.isNumeric() &&
        name.endsWith(wanted) &&
        !name.removeEnd(wanted).right(1).isNumeric()
      ) {
        match = i;
        matches++;
      }
    }
    return matches == 1 ? match : -1;
  }

  /** Open dispute case per invoice Id, for this customer only. */
  public static Map<Id, Case> openDisputes(
    String contactId,
    List<BL_Invoice__c> invoices
  ) {
    Map<Id, Case> found = new Map<Id, Case>();
    if (invoices.isEmpty()) {
      return found;
    }
    for (Case c : [
      SELECT CaseNumber, Status, BL_Invoice__c
      FROM Case
      WHERE
        BL_Invoice__c IN :invoices
        AND ContactId = :contactId
        AND IsClosed = FALSE
      WITH SYSTEM_MODE
      ORDER BY CreatedDate DESC
      LIMIT 200
    ]) {
      if (!found.containsKey(c.BL_Invoice__c)) {
        found.put(c.BL_Invoice__c, c);
      }
    }
    return found;
  }

  /** Currency code of the invoice, also in orgs with one currency. */
  public static String currencyOf(BL_Invoice__c invoice) {
    return UserInfo.isMultiCurrencyOrganization()
      ? (String) invoice.get('CurrencyIsoCode')
      : UserInfo.getDefaultCurrency();
  }

  /** For example "USD 1234.50" or "-USD 10.00". */
  public static String money(Decimal amount, String iso) {
    Decimal value = (amount == null ? 0 : amount)
      .setScale(2, RoundingMode.HALF_UP);
    return (value < 0 ? '-' : '') +
      iso +
      ' ' +
      Math.abs(value).setScale(2).toPlainString();
  }

  /** For example "5 Mar 2026": the same in every locale. */
  public static String day(Date value) {
    return value == null
      ? 'not set'
      : DateTime.newInstance(value, Time.newInstance(12, 0, 0, 0))
          .format('d MMM yyyy');
  }
}
