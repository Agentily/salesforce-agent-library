/**
 * The only class that reads invoices and promises for Collections_Assistant.
 * Runs in user mode: users see only what is shared with them.
 * To use another billing source, replace getOpenInvoices().
 */
public with sharing class CO_Ledger {
  public static final Integer MAX_INVOICES = 3000;
  private static final Integer MAX_PROMISES = 2000;

  /** Everything that was read, by account. */
  public class Book {
    public Map<Id, CO_Position> positionsByAccountId = new Map<Id, CO_Position>();
    /** Overdue invoices whose contact has no account, or one the user can't see. */
    public Integer overdueWithoutAccount = 0;
    /** Open invoices that can't be overdue, because they have no due date. */
    public Integer withoutDueDate = 0;
    /** Whether there were more open invoices than MAX_INVOICES. */
    public Boolean isTruncated = false;

    private CO_Position getPosition(Id accountId, String accountName) {
      if (!positionsByAccountId.containsKey(accountId)) {
        positionsByAccountId.put(
          accountId,
          new CO_Position(accountId, accountName)
        );
      }
      return positionsByAccountId.get(accountId);
    }
  }

  /**
   * Reads what accounts owe and promised.
   * @param accountIds The accounts to read, or null for all of them
   * @return Open invoices and open promises, by account
   */
  public static Book load(Set<Id> accountIds) {
    Book result = new Book();
    List<BL_Invoice__c> records = getOpenInvoices(accountIds);
    if (records.size() > MAX_INVOICES) {
      result.isTruncated = true;
      records.remove(records.size() - 1);
    }
    Set<Id> disputedIds = CO_SafetyChecks.getDisputedInvoiceIds(
      new Map<Id, BL_Invoice__c>(records).keySet()
    );
    for (BL_Invoice__c record : records) {
      CO_Position.Invoice item = toInvoice(
        record,
        disputedIds.contains(record.Id)
      );
      result.withoutDueDate += item.dueDate == null ? 1 : 0;
      Id accountId = record.Contact__r?.AccountId;
      if (accountId == null || record.Contact__r.Account == null) {
        result.overdueWithoutAccount += item.getDaysOverdue() > 0 ? 1 : 0;
      } else {
        result.getPosition(accountId, record.Contact__r.Account.Name)
          .invoices.add(item);
      }
    }
    for (CO_Promise__c record : getOpenPromises(accountIds)) {
      result.getPosition(record.Account__c, record.Account__r.Name)
        .promises.add(toPromise(record));
    }
    return result;
  }

  private static List<BL_Invoice__c> getOpenInvoices(Set<Id> accountIds) {
    // CurrencyIsoCode exists only in orgs with several currencies, so the query
    // is built here. No user text is ever put into it.
    String query =
      'SELECT Id, Name, Due_Date__c, Balance_Due__c, CreatedDate, Contact__c, ' +
      'Contact__r.Name, Contact__r.AccountId, Contact__r.Account.Name' +
      (UserInfo.isMultiCurrencyOrganization() ? ', CurrencyIsoCode' : '') +
      ' FROM BL_Invoice__c WHERE Status__c = \'Open\' AND Balance_Due__c > 0' +
      (accountIds == null ? '' : ' AND Contact__r.AccountId IN :accountIds') +
      ' ORDER BY Due_Date__c ASC NULLS LAST, Name ASC, Id ASC LIMIT :maximum';
    return Database.queryWithBinds(
      query,
      new Map<String, Object>{
        'accountIds' => accountIds,
        'maximum' => MAX_INVOICES + 1
      },
      AccessLevel.USER_MODE
    );
  }

  private static List<CO_Promise__c> getOpenPromises(Set<Id> accountIds) {
    if (accountIds == null) {
      return [
        SELECT
          Name,
          Account__c,
          Account__r.Name,
          Amount__c,
          Currency_Code__c,
          Promise_Date__c,
          Open_Balance_Before__c,
          CreatedDate
        FROM CO_Promise__c
        WHERE Status__c = 'Open'
        WITH USER_MODE
        ORDER BY Promise_Date__c ASC, Name ASC
        LIMIT :MAX_PROMISES
      ];
    }
    return [
      SELECT
        Name,
        Account__c,
        Account__r.Name,
        Amount__c,
        Currency_Code__c,
        Promise_Date__c,
        Open_Balance_Before__c,
        CreatedDate
      FROM CO_Promise__c
      WHERE Status__c = 'Open' AND Account__c IN :accountIds
      WITH USER_MODE
      ORDER BY Promise_Date__c ASC, Name ASC
      LIMIT :MAX_PROMISES
    ];
  }

  private static CO_Position.Invoice toInvoice(
    BL_Invoice__c record,
    Boolean isDisputed
  ) {
    CO_Position.Invoice item = new CO_Position.Invoice();
    item.invoiceId = record.Id;
    item.invoiceNumber = record.Name;
    item.contactId = record.Contact__c;
    item.contactName = record.Contact__r?.Name;
    item.dueDate = record.Due_Date__c;
    item.balance = record.Balance_Due__c;
    item.currencyCode = UserInfo.isMultiCurrencyOrganization()
      ? (String) record.get('CurrencyIsoCode')
      : UserInfo.getDefaultCurrency();
    item.createdOn = record.CreatedDate;
    item.isDisputed = isDisputed;
    return item;
  }

  private static CO_Position.Promise toPromise(CO_Promise__c record) {
    CO_Position.Promise item = new CO_Position.Promise();
    item.promiseNumber = record.Name;
    item.amount = record.Amount__c;
    item.currencyCode = record.Currency_Code__c;
    item.promiseDate = record.Promise_Date__c;
    item.createdOn = record.CreatedDate;
    item.openBalanceBefore = record.Open_Balance_Before__c;
    return item;
  }
}
