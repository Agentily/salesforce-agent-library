@isTest
private class BL_BillingTest {
  @TestSetup
  static void setup() {
    List<Contact> people = new List<Contact>{
      new Contact(LastName = 'Owner', Email = 'owner@example.com'),
      new Contact(LastName = 'Other', Email = 'other@example.com'),
      new Contact(LastName = 'Empty', Email = 'empty@example.com')
    };
    insert people;
    Date today = Date.today();
    List<BL_Invoice__c> invoices = new List<BL_Invoice__c>{
      invoice(people[0], 'INV-1001', today.addDays(-40), 'Paid', 53.90),
      invoice(people[0], 'INV-1002', today.addDays(-20), 'Open', 20),
      invoice(people[0], 'INV-1003', today.addDays(-5), 'Void', 0),
      invoice(people[0], 'INV-1004', today, 'Draft', 0),
      invoice(people[1], 'INV-2001', today, 'Open', 0)
    };
    insert invoices;
    insert new List<BL_Invoice_Line__c>{
      line(invoices[0], 'Monthly plan', 'Subscription', 49),
      line(invoices[0], 'Paper invoice', 'One-time', 4.90),
      line(invoices[1], 'Monthly plan', 'Subscription', 59),
      new BL_Invoice_Line__c(
        Invoice__c = invoices[1].Id,
        Name = 'Extra usage',
        Charge_Type__c = 'Usage',
        Amount__c = 30,
        Quantity__c = 200,
        Unit_Price__c = 0.15,
        Period_Start__c = today.addDays(-50),
        Period_End__c = today.addDays(-20),
        Explanation__c = 'You used 200 units more than your plan includes.'
      ),
      line(invoices[1], 'Loyalty discount', 'Discount', -10),
      line(invoices[2], 'Setup fee', 'One-time', 75),
      line(invoices[3], 'Draft secret', 'One-time', 99),
      line(invoices[4], 'Other customer plan', 'Subscription', 500)
    };
  }

  private static BL_Invoice__c invoice(
    Contact owner,
    String num,
    Date issued,
    String status,
    Decimal paid
  ) {
    return new BL_Invoice__c(
      Contact__c = owner.Id,
      Name = num,
      Invoice_Date__c = issued,
      Due_Date__c = issued.addDays(14),
      Status__c = status,
      Amount_Paid__c = paid
    );
  }

  private static BL_Invoice_Line__c line(
    BL_Invoice__c inv,
    String name,
    String type,
    Decimal amount
  ) {
    return new BL_Invoice_Line__c(
      Invoice__c = inv.Id,
      Name = name,
      Charge_Type__c = type,
      Amount__c = amount
    );
  }

  private static Id person(String name) {
    return [SELECT Id FROM Contact WHERE LastName = :name].Id;
  }

  private static BL_BillingLookup.Result look(String contactId, String view) {
    BL_BillingLookup.Request req = new BL_BillingLookup.Request();
    req.contactId = contactId;
    req.view = view;
    return BL_BillingLookup.execute(
      new List<BL_BillingLookup.Request>{ req }
    )[0];
  }

  private static BL_PrepareDispute.Result prepare(
    String contactId,
    String num,
    String charge,
    String reason
  ) {
    BL_PrepareDispute.Request req = new BL_PrepareDispute.Request();
    req.contactId = contactId;
    req.invoiceRef = num;
    req.charge = charge;
    req.reason = reason;
    return BL_PrepareDispute.execute(
      new List<BL_PrepareDispute.Request>{ req }
    )[0];
  }

  private static BL_OpenDispute.Result save(
    String contactId,
    String num,
    String charge,
    String reason,
    String summary
  ) {
    BL_OpenDispute.Request req = new BL_OpenDispute.Request();
    req.contactId = contactId;
    req.invoiceRef = num;
    req.charge = charge;
    req.reason = reason;
    req.confirmedSummary = summary;
    return BL_OpenDispute.execute(new List<BL_OpenDispute.Request>{ req })[0];
  }

  private static void has(String text, String expected) {
    Assert.isTrue(
      text != null && text.contains(expected),
      'Expected "' + expected + '" in: ' + text
    );
  }

  @isTest
  static void overviewShowsOnlyOwnIssuedInvoices() {
    BL_BillingLookup.Result res = look(person('Owner'), 'all');
    Assert.isTrue(res.isSuccess, 'Error: ' + res.errorMessage);
    has(res.billingData, 'Total balance to pay: ');
    has(res.billingData, ' 59.00 (of which overdue: ');
    has(res.billingData, '3 of 3');
    has(res.billingData, 'status: Overdue');
    Assert.isFalse(res.billingData.contains('INV-1004'), 'Drafts are hidden');
    Assert.isFalse(
      res.billingData.contains('INV-2001'),
      'Another customer\'s invoice must never be returned'
    );
  }

  @isTest
  static void detailExplainsChargesAndChanges() {
    BL_BillingLookup.Result res = look(person('Owner'), '#1002');
    Assert.isTrue(res.isSuccess, 'Error: ' + res.errorMessage);
    has(res.billingData, 'INV-1002');
    has(res.billingData, '200 x ');
    has(res.billingData, 'You used 200 units more');
    has(res.billingData, 'no explanation on record');
    has(res.billingData, 'previous invoice, INV-1001');
    has(res.billingData, ' 25.10 higher');
    has(res.billingData, '- new: Extra usage');
    has(res.billingData, '- changed: Monthly plan');
    has(res.billingData, '- no longer there: Paper invoice');
    has(look(person('Owner'), 'latest').billingData, 'nothing to pay');
  }

  @isTest
  static void otherCustomersInvoiceLooksMissing() {
    BL_BillingLookup.Result denied = look(person('Owner'), 'INV-2001');
    BL_BillingLookup.Result missing = look(person('Owner'), 'INV-9999');
    Assert.isFalse(denied.isSuccess);
    Assert.isNull(denied.billingData);
    Assert.areEqual(missing.errorMessage, denied.errorMessage);
    Assert.areEqual(
      missing.errorMessage,
      look(person('Owner'), 'INV-1004').errorMessage,
      'A draft must look missing too'
    );
    BL_PrepareDispute.Result dispute = prepare(
      person('Owner'),
      'INV-2001',
      'all',
      'Wrong'
    );
    Assert.isFalse(dispute.isSuccess);
    Assert.areEqual(missing.errorMessage, dispute.errorMessage);
  }

  @isTest
  static void blankOrInvalidContactGetsNothing() {
    Id invoiceId = [SELECT Id FROM BL_Invoice__c LIMIT 1].Id;
    for (
      String bad : new List<String>{ null, '', 'not-an-id', (String) invoiceId }
    ) {
      Assert.isFalse(look(bad, 'all').isSuccess, 'Contact: ' + bad);
      Assert.isFalse(
        save(bad, 'INV-1002', 'all', 'Wrong', 'x').isSuccess,
        'Contact: ' + bad
      );
    }
    Assert.isFalse(look(person('Empty'), 'all').isSuccess);
    Assert.areEqual(0, [SELECT COUNT() FROM Case]);
  }

  @isTest
  static void confirmedDisputeOpensOneCase() {
    Id owner = person('Owner');
    String reason = 'I did not use this. My card is 4111 1111 1111 1111.';
    BL_PrepareDispute.Result ready = prepare(
      owner,
      '1002',
      'extra usage',
      reason
    );
    Assert.isTrue(ready.isSuccess, 'Error: ' + ready.errorMessage);
    has(ready.summary, 'Extra usage, ');
    Assert.areEqual(0, [SELECT COUNT() FROM Case], 'Preparing saves nothing');

    BL_OpenDispute.Result res = save(
      owner,
      '1002',
      'extra usage',
      reason,
      ready.summary
    );
    Assert.isTrue(res.isSuccess, 'Error: ' + res.errorMessage);
    Case saved = [
      SELECT CaseNumber, ContactId, Description, BL_Invoice__r.Name
      FROM Case
    ];
    Assert.areEqual(res.caseNumber, saved.CaseNumber);
    Assert.areEqual(owner, saved.ContactId);
    Assert.areEqual('INV-1002', saved.BL_Invoice__r.Name);
    Assert.isFalse(saved.Description.contains('4111'), 'Card must be removed');
    has(saved.Description, '[removed]');

    BL_OpenDispute.Result again = save(
      owner,
      '1002',
      'extra usage',
      reason,
      ready.summary
    );
    Assert.isFalse(again.isSuccess);
    has(again.errorMessage, saved.CaseNumber);
    has(look(owner, 'all').billingData, 'open dispute: case ');
    has(look(owner, 'INV-1002').billingData, saved.CaseNumber);
    Assert.areEqual(1, [SELECT COUNT() FROM Case]);
  }

  @isTest
  static void changedInvoiceIsNotDisputed() {
    Id owner = person('Owner');
    BL_PrepareDispute.Result ready = prepare(owner, 'INV-1002', 'all', 'Wrong');
    Assert.isTrue(ready.isSuccess, 'Error: ' + ready.errorMessage);
    insert line(
      [SELECT Id FROM BL_Invoice__c WHERE Name = 'INV-1002'],
      'Late fee',
      'Late fee',
      5
    );
    BL_OpenDispute.Result res = save(
      owner,
      'INV-1002',
      'all',
      'Wrong',
      ready.summary
    );
    Assert.isFalse(res.isSuccess);
    has(res.errorMessage, 'has changed');
    Assert.areEqual(0, [SELECT COUNT() FROM Case]);
  }

  @isTest
  static void unclearOrImpossibleDisputesAreRefused() {
    Id owner = person('Owner');
    has(
      prepare(owner, 'INV-1002', 'banana', 'Wrong').errorMessage,
      'Monthly plan'
    );
    has(prepare(owner, 'INV-1002', null, 'Wrong').errorMessage, 'which charge');
    has(
      prepare(owner, 'INV-1002', 'the monthly plan charge', 'Wrong').summary,
      'Disputed: Monthly plan'
    );
    has(
      prepare(owner, 'INV-1002', 'monthly plan and extra usage', 'Wrong')
        .errorMessage,
      'which charge'
    );
    has(prepare(owner, 'INV-1002', 'all', ' ').errorMessage, 'reason');
    has(prepare(owner, 'INV-1003', 'all', 'Wrong').errorMessage, 'cancelled');
  }

  @isTest
  static void paymentDetailsAreRemoved() {
    for (
      String secret : new List<String>{
        '4111111111111111',
        '4111-1111-1111-1111',
        'GB82 WEST 1234 5698 7654 32',
        'DE89370400440532013000'
      }
    ) {
      Assert.areEqual(
        'Use [removed] please',
        BL_PrepareDispute.hidePaymentDetails('Use ' + secret + ' please')
      );
    }
    String harmless = 'INV-1002 was 1,234.50 on 2026-01-15, call 555 0100';
    Assert.areEqual(harmless, BL_PrepareDispute.hidePaymentDetails(harmless));
  }

  @isTest
  static void saveFailureIsReportedAndRolledBack() {
    Id owner = person('Owner');
    String longName = 'X'.repeat(80);
    BL_Invoice__c inv = [SELECT Id FROM BL_Invoice__c WHERE Name = 'INV-1002'];
    BL_PrepareDispute.Result ready = prepare(owner, 'INV-1002', 'all', 'Wrong');
    // Text that is not the confirmed text must never be saved.
    BL_OpenDispute.Result res = save(
      owner,
      'INV-1002',
      'all',
      longName,
      ready.summary
    );
    Assert.isFalse(res.isSuccess);
    has(res.errorMessage, 'Nothing was saved');
    // A closed dispute does not block a new one.
    insert new Case(
      ContactId = owner,
      BL_Invoice__c = inv.Id,
      Subject = 'Old',
      Status = [SELECT ApiName FROM CaseStatus WHERE IsClosed = TRUE LIMIT 1]
      .ApiName
    );
    Assert.isTrue(prepare(owner, 'INV-1002', 'all', 'Wrong').isSuccess);
  }

  @isTest
  static void worksWithOnlyThePackagedPermissionSet() {
    Id owner = person('Owner');
    User agentLike = new User(
      Alias = 'blagent',
      LastName = 'Agent',
      Email = 'agent@example.com',
      Username = 'bl.' + UserInfo.getOrganizationId() + '@agent.example.com',
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name IN ('Minimum Access - Salesforce', 'Standard User')
        ORDER BY Name
        LIMIT 1
      ]
      .Id,
      TimeZoneSidKey = 'GMT',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US'
    );
    insert agentLike;
    insert new PermissionSetAssignment(
      AssigneeId = agentLike.Id,
      PermissionSetId = [
        SELECT Id
        FROM PermissionSet
        WHERE Name = 'Billing_Help_Access'
      ]
      .Id
    );
    System.runAs(agentLike) {
      Assert.isTrue(look(owner, 'all').isSuccess, 'Balance should work');
      BL_PrepareDispute.Result ready = prepare(
        owner,
        'INV-1002',
        'all',
        'Wrong'
      );
      BL_OpenDispute.Result res = save(
        owner,
        'INV-1002',
        'all',
        'Wrong',
        ready.summary
      );
      Assert.isTrue(res.isSuccess, 'Error: ' + res.errorMessage);
    }
  }
}
