/** Creates the records and in-memory positions used by the Collections_Assistant tests. */
@IsTest
public with sharing class CO_TestData {
  public static final Integer BULK_SIZE = 251;
  public static final String ACCOUNT_NAME = 'Alder Example Ltd';
  public static final String ACCESS = 'CO_Collections_Assistant_Access';
  private static final String RUNNER_NAME = 'Collections Runner Example';
  private static final String CONTACT_NAME = 'Example Payer';

  /**
   * Creates the user the tests run as: the profile of the user who started them,
   * plus the packaged access, which even administrators lack after a deploy.
   * Call it from @TestSetup.
   */
  public static void createRunner() {
    insertUser(UserInfo.getProfileId(), RUNNER_NAME, ACCESS);
  }

  /**
   * Finds the user made by createRunner().
   * @return The user to pass to System.runAs
   */
  public static User getRunner() {
    return [SELECT Id FROM User WHERE LastName = :RUNNER_NAME LIMIT 1];
  }

  /**
   * Gives the currency of the test invoices.
   * @return The currency invoices have in this org
   */
  public static String getCurrency() {
    return UserInfo.getDefaultCurrency();
  }

  /**
   * Writes an amount in the test currency.
   * @param amount For example "1,250.00"
   * @return The amount as the agent writes it, in this org's currency
   */
  public static String money(String amount) {
    return getCurrency() + ' ' + amount;
  }

  /**
   * Creates accounts, each with a contact.
   * @param names One account is created for each name
   * @return One contact for each account
   */
  public static List<Contact> createCustomers(List<String> names) {
    List<Account> accounts = new List<Account>();
    for (String name : names) {
      accounts.add(new Account(Name = name));
    }
    insert accounts;
    List<Contact> contacts = new List<Contact>();
    for (Account customer : accounts) {
      contacts.add(
        new Contact(LastName = CONTACT_NAME, AccountId = customer.Id)
      );
    }
    insert contacts;
    return contacts;
  }

  /**
   * Creates one account with a contact.
   * @param name Account name
   * @return The contact of a new account
   */
  public static Contact createCustomer(String name) {
    return createCustomers(new List<String>{ name })[0];
  }

  /**
   * Creates enough customers for a bulk test.
   * @return BULK_SIZE new contacts, each with its own account
   */
  public static List<Contact> createManyCustomers() {
    List<String> names = new List<String>();
    for (Integer i = 0; i < BULK_SIZE; i++) {
      names.add('Bulk Example ' + String.valueOf(1000 + i));
    }
    return createCustomers(names);
  }

  /**
   * Creates one open invoice, with one charge, for each contact.
   * @param contacts The customers
   * @param numberPrefix Start of the invoice number; a counter is added
   * @param daysOverdue Days since the due date; negative if not due yet, null for no due date
   * @param amount Amount to pay
   * @return The invoices
   */
  public static List<BL_Invoice__c> createInvoices(
    List<Contact> contacts,
    String numberPrefix,
    Integer daysOverdue,
    Decimal amount
  ) {
    List<BL_Invoice__c> invoices = new List<BL_Invoice__c>();
    for (Integer i = 0; i < contacts.size(); i++) {
      invoices.add(
        new BL_Invoice__c(
          Name = numberPrefix + '-' + (i + 1),
          Contact__c = contacts[i].Id,
          Invoice_Date__c = Date.today().addDays(-120),
          Due_Date__c = daysOverdue == null
            ? null
            : Date.today().addDays(-daysOverdue),
          Status__c = 'Open',
          Amount_Paid__c = 0
        )
      );
    }
    insert invoices;
    List<BL_Invoice_Line__c> charges = new List<BL_Invoice_Line__c>();
    for (BL_Invoice__c invoice : invoices) {
      charges.add(
        new BL_Invoice_Line__c(
          Invoice__c = invoice.Id,
          Name = 'Example plan',
          Charge_Type__c = 'Subscription',
          Amount__c = amount
        )
      );
    }
    insert charges;
    return invoices;
  }

  /**
   * Creates one open invoice with one charge.
   * @param customer The customer
   * @param numberPrefix Start of the invoice number; "-1" is added
   * @param daysOverdue Days since the due date
   * @param amount Amount to pay
   * @return The invoice
   */
  public static BL_Invoice__c createInvoice(
    Contact customer,
    String numberPrefix,
    Integer daysOverdue,
    Decimal amount
  ) {
    return createInvoices(
      new List<Contact>{ customer },
      numberPrefix,
      daysOverdue,
      amount
    )[0];
  }

  /**
   * Creates a dispute.
   * @param invoice The invoice to dispute
   * @return An open case linked to it
   */
  public static Case createDispute(BL_Invoice__c invoice) {
    Case dispute = new Case(
      Subject = 'Example dispute',
      ContactId = invoice.Contact__c,
      BL_Invoice__c = invoice.Id
    );
    insert dispute;
    return dispute;
  }

  /**
   * Creates an open promise.
   * @param accountId The account
   * @param amount Amount promised
   * @param daysFromToday Promise date; negative for the past
   * @param openBalanceBefore Open balance when it was logged
   * @return The promise
   */
  public static CO_Promise__c createPromise(
    Id accountId,
    Decimal amount,
    Integer daysFromToday,
    Decimal openBalanceBefore
  ) {
    CO_Promise__c promise = new CO_Promise__c(
      Account__c = accountId,
      Amount__c = amount,
      Currency_Code__c = getCurrency(),
      Promise_Date__c = Date.today().addDays(daysFromToday),
      Open_Balance_Before__c = openBalanceBefore
    );
    insert promise;
    return promise;
  }

  /**
   * Creates a finance user.
   * @param permissionSetName Permission set to assign, or null for none
   * @return A user with minimum access
   */
  public static User createUser(String permissionSetName) {
    Id profileId = [
      SELECT Id
      FROM Profile
      WHERE Name IN ('Minimum Access - Salesforce', 'Standard User')
      ORDER BY Name
      LIMIT 1
    ]
    .Id;
    return insertUser(profileId, 'Finance Example', permissionSetName);
  }

  private static User insertUser(
    Id profileId,
    String lastName,
    String permissionSetName
  ) {
    User person = new User(
      Alias = 'cotest',
      LastName = lastName,
      Email = 'finance@example.com',
      Username = 'co.' +
        UserInfo.getOrganizationId() +
        '.' +
        lastName.deleteWhitespace().toLowerCase() +
        '@finance.example.com',
      ProfileId = profileId,
      TimeZoneSidKey = 'GMT',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US'
    );
    insert person;
    if (permissionSetName != null) {
      insert new PermissionSetAssignment(
        AssigneeId = person.Id,
        PermissionSetId = [
          SELECT Id
          FROM PermissionSet
          WHERE Name = :permissionSetName
          LIMIT 1
        ]
        .Id
      );
    }
    return person;
  }

  /**
   * Gives a user the records of one customer, as a sharing rule would.
   * @param customer The customer
   * @param ownerId The user
   */
  public static void giveCustomerTo(Contact customer, Id ownerId) {
    update new Account(Id = customer.AccountId, OwnerId = ownerId);
    update new Contact(Id = customer.Id, OwnerId = ownerId);
    List<BL_Invoice__c> invoices = [
      SELECT Id
      FROM BL_Invoice__c
      WHERE Contact__c = :customer.Id
      LIMIT 100
    ];
    for (BL_Invoice__c invoice : invoices) {
      invoice.OwnerId = ownerId;
    }
    update invoices;
  }

  /**
   * Builds a position without saving records.
   * @param name Account name
   * @return A position in memory, with no invoices or promises
   */
  public static CO_Position buildPosition(String name) {
    return new CO_Position(null, name);
  }

  /**
   * Adds an invoice to a position in memory, in any currency.
   * @param position The position
   * @param daysOverdue Days since the due date
   * @param balance Amount to pay
   * @param currencyCode Currency of the invoice
   * @return The invoice
   */
  public static CO_Position.Invoice addInvoice(
    CO_Position position,
    Integer daysOverdue,
    Decimal balance,
    String currencyCode
  ) {
    CO_Position.Invoice item = new CO_Position.Invoice();
    item.invoiceNumber = 'MEM-' + (position.invoices.size() + 1);
    item.dueDate = Date.today().addDays(-daysOverdue);
    item.balance = balance;
    item.currencyCode = currencyCode;
    item.createdOn = Datetime.now().addDays(-100);
    position.invoices.add(item);
    return item;
  }

  /**
   * Adds a promise to a position in memory, in any currency.
   * @param position The position
   * @param daysFromToday Promise date; negative for the past
   * @param amount Amount promised
   * @param currencyCode Currency of the promise
   * @param openBalanceBefore Open balance when it was logged
   * @return The promise
   */
  public static CO_Position.Promise addPromise(
    CO_Position position,
    Integer daysFromToday,
    Decimal amount,
    String currencyCode,
    Decimal openBalanceBefore
  ) {
    CO_Position.Promise item = new CO_Position.Promise();
    item.promiseNumber = 'PR-MEM';
    item.promiseDate = Date.today().addDays(daysFromToday);
    item.amount = amount;
    item.currencyCode = currencyCode;
    item.openBalanceBefore = openBalanceBefore;
    item.createdOn = Datetime.now().addDays(-50);
    position.promises.add(item);
    return item;
  }
}
