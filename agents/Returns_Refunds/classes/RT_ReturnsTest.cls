/** Tests for the Returns and Refunds agent. They set their own policy, so they pass whatever yours says. */
@isTest
private class RT_ReturnsTest {
  private static final Date TODAY = Date.today();

  @TestSetup
  static void setup() {
    insert new List<Contact>{
      new Contact(LastName = 'Owner', Email = 'owner@example.com'),
      new Contact(LastName = 'Other', Email = 'other@example.com')
    };
    insert new Account(Name = 'Test Account');
    Id book = Test.getStandardPricebookId();
    List<Product2> products = new List<Product2>{
      new Product2(Name = 'Desk Lamp', IsActive = true),
      new Product2(Name = 'Voucher', IsActive = true, Family = 'Gift Card')
    };
    insert products;
    List<PricebookEntry> entries = new List<PricebookEntry>();
    for (Product2 p : products) {
      entries.add(
        new PricebookEntry(
          Pricebook2Id = book,
          Product2Id = p.Id,
          UnitPrice = 10,
          IsActive = true
        )
      );
    }
    insert entries;
    makeOrder('RECENT', TODAY.addDays(-5), true, entries);
    makeOrder('LASTDAY', TODAY.addDays(-30), true, entries);
    makeOrder('OLD', TODAY.addDays(-31), true, entries);
    makeOrder('FUTURE', TODAY.addDays(5), true, entries);
    makeOrder('DRAFT', TODAY.addDays(-5), false, entries);
  }

  private static void makeOrder(
    String name,
    Date startDate,
    Boolean makeActive,
    List<PricebookEntry> entries
  ) {
    Order o = new Order(
      Name = name,
      AccountId = [SELECT Id FROM Account LIMIT 1]
      .Id,
      BillToContactId = contactId('Owner'),
      EffectiveDate = startDate,
      Status = 'Draft',
      Pricebook2Id = Test.getStandardPricebookId()
    );
    insert o;
    // One insert each, so the order product numbers follow this order.
    for (PricebookEntry e : entries) {
      insert new OrderItem(
        OrderId = o.Id,
        PricebookEntryId = e.Id,
        Quantity = 3,
        UnitPrice = 10
      );
    }
    if (makeActive) {
      o.Status = 'Activated';
      update o;
    }
  }

  private static Id contactId(String lastName) {
    return [SELECT Id FROM Contact WHERE LastName = :lastName].Id;
  }

  private static String orderNumber(String name) {
    return [SELECT OrderNumber FROM Order WHERE Name = :name].OrderNumber;
  }

  private static Id lampId(String orderName) {
    return [
      SELECT Id
      FROM OrderItem
      WHERE Order.Name = :orderName AND Product2.Name = 'Desk Lamp'
    ]
    .Id;
  }

  private static void usePolicy() {
    RT_ReturnRules.cachedPolicy = new RT_Return_Policy__mdt(
      Window_Days__c = 30,
      Excluded_Product_Families__c = 'Final Sale; gift card',
      Customer_Note__c = 'Keep the box.'
    );
  }

  private static RT_GetOrder.Result getOrder(String contact, String num) {
    RT_GetOrder.Request req = new RT_GetOrder.Request();
    req.contactId = contact;
    req.orderNumber = num;
    return RT_GetOrder.execute(new List<RT_GetOrder.Request>{ req })[0];
  }

  private static RT_CheckReturn.Result check(
    String contact,
    String num,
    String item,
    String quantity
  ) {
    RT_CheckReturn.Request req = new RT_CheckReturn.Request();
    req.contactId = contact;
    req.orderNumber = num;
    req.itemNumber = item;
    req.quantity = quantity;
    req.reason = 'Broken';
    return RT_CheckReturn.execute(new List<RT_CheckReturn.Request>{ req })[0];
  }

  private static RT_OpenReturn.Result open(
    String contact,
    String itemId,
    String quantity
  ) {
    RT_OpenReturn.Request req = new RT_OpenReturn.Request();
    req.contactId = contact;
    req.orderItemId = itemId;
    req.quantity = quantity;
    req.reason = 'Broken';
    return RT_OpenReturn.execute(new List<RT_OpenReturn.Request>{ req })[0];
  }

  private static RT_MyReturns.Result returns(String contact, String num) {
    RT_MyReturns.Request req = new RT_MyReturns.Request();
    req.contactId = contact;
    req.returnNumber = num;
    return RT_MyReturns.execute(new List<RT_MyReturns.Request>{ req })[0];
  }

  private static RT_MyOrders.Result orders(String contact) {
    RT_MyOrders.Request req = new RT_MyOrders.Request();
    req.contactId = contact;
    return RT_MyOrders.execute(new List<RT_MyOrders.Request>{ req })[0];
  }

  @isTest
  static void orderShowsWhatCanBeReturned() {
    usePolicy();
    String num = orderNumber('RECENT');
    RT_GetOrder.Result res = getOrder(contactId('Owner'), num);
    Assert.isTrue(res.isSuccess, res.errorMessage);
    Assert.isTrue(
      res.orderDetails.contains(
        '1. Desk Lamp, quantity 3: can be returned, up to 3'
      ),
      res.orderDetails
    );
    Assert.isTrue(
      res.orderDetails.contains('2. Voucher, quantity 3: cannot be returned'),
      res.orderDetails
    );
    String shortForm = '#' + num.replaceFirst('^0+', '');
    Assert.isTrue(
      getOrder(contactId('Owner'), shortForm).isSuccess,
      'Order numbers without leading zeros should work'
    );
  }

  @isTest
  static void windowIncludesTheLastDay() {
    usePolicy();
    Id owner = contactId('Owner');
    Assert.isTrue(check(owner, orderNumber('LASTDAY'), '1', '1').isSuccess);
    RT_CheckReturn.Result old = check(owner, orderNumber('OLD'), '1', '1');
    Assert.isFalse(old.isSuccess);
    Assert.isTrue(old.errorMessage.contains('period ended'), old.errorMessage);
  }

  @isTest
  static void inactiveAndFutureOrdersAreRefused() {
    usePolicy();
    Id owner = contactId('Owner');
    Assert.isTrue(
      check(owner, orderNumber('DRAFT'), '1', '1')
        .errorMessage.contains('not active')
    );
    Assert.isTrue(
      check(owner, orderNumber('FUTURE'), '1', '1')
        .errorMessage.contains('not started')
    );
    Assert.isFalse(open(owner, lampId('DRAFT'), '1').isSuccess);
  }

  @isTest
  static void otherCustomerSeesNothing() {
    usePolicy();
    Id other = contactId('Other');
    String num = orderNumber('RECENT');
    RT_GetOrder.Result denied = getOrder(other, num);
    Assert.isFalse(denied.isSuccess);
    Assert.isNull(denied.orderDetails);
    Assert.areEqual(
      getOrder(other, '99999999').errorMessage,
      denied.errorMessage,
      'Messages must not reveal that the order exists'
    );
    Assert.isFalse(check(other, num, '1', '1').isSuccess);
    Assert.isFalse(open(other, lampId('RECENT'), '1').isSuccess);
    Assert.areEqual(0, [SELECT COUNT() FROM Case], 'Nothing may be saved');
    Assert.isTrue(orders(other).orders.startsWith('No orders'));
  }

  @isTest
  static void otherCustomerCannotReadReturn() {
    usePolicy();
    String num = open(contactId('Owner'), lampId('RECENT'), '1').returnNumber;
    RT_MyReturns.Result denied = returns(contactId('Other'), num);
    Assert.isFalse(denied.isSuccess);
    Assert.areEqual(
      returns(contactId('Other'), '99999999').errorMessage,
      denied.errorMessage
    );
    Assert.isFalse(returns(contactId('Other'), 'all').isSuccess);
  }

  @isTest
  static void openCreatesCaseForReview() {
    usePolicy();
    Id owner = contactId('Owner');
    RT_CheckReturn.Result proposal = check(
      owner,
      orderNumber('RECENT'),
      '1',
      '2'
    );
    Assert.isTrue(proposal.isSuccess, proposal.errorMessage);
    Assert.isTrue(proposal.proposal.contains('Quantity: 2'));
    RT_OpenReturn.Result res = open(owner, proposal.orderItemId, '2');
    Assert.isTrue(res.isSuccess, res.errorMessage);
    Case c = [
      SELECT
        CaseNumber,
        ContactId,
        Description,
        Return_Quantity__c,
        Return_Order_Product__c
      FROM Case
    ];
    Assert.areEqual(c.CaseNumber, res.returnNumber);
    Assert.areEqual(owner, c.ContactId);
    Assert.areEqual(2, c.Return_Quantity__c);
    Assert.areEqual(lampId('RECENT'), c.Return_Order_Product__c);
    Assert.isTrue(c.Description.contains('No refund has been approved'));
  }

  @isTest
  static void sameUnitsCannotBeReturnedTwice() {
    usePolicy();
    Id owner = contactId('Owner');
    Id lamp = lampId('RECENT');
    Assert.isTrue(open(owner, lamp, '2').isSuccess);
    Assert.isFalse(open(owner, lamp, '2').isSuccess, 'Only one is left');
    Assert.isTrue(
      check(owner, orderNumber('RECENT'), '1', '2')
        .errorMessage.contains('between 1 and 1')
    );
    Assert.isTrue(open(owner, lamp, '1').isSuccess);
    Assert.isTrue(
      open(owner, lamp, '1').errorMessage.contains('already been requested')
    );
    Assert.areEqual(2, [SELECT COUNT() FROM Case]);
  }

  @isTest
  static void excludedProductCannotBeSaved() {
    usePolicy();
    Id voucher = [
      SELECT Id
      FROM OrderItem
      WHERE Order.Name = 'RECENT' AND Product2.Name = 'Voucher'
    ]
    .Id;
    RT_OpenReturn.Result res = open(contactId('Owner'), voucher, '1');
    Assert.isFalse(res.isSuccess);
    Assert.isTrue(res.errorMessage.contains('kind of product'));
  }

  @isTest
  static void badValuesAreRefused() {
    usePolicy();
    Id owner = contactId('Owner');
    String num = orderNumber('RECENT');
    for (
      String quantity : new List<String>{ '0', '-1', '1.5', '4', 'two', null }
    ) {
      Assert.isFalse(
        check(owner, num, '1', quantity).isSuccess,
        'Quantity: ' + quantity
      );
      Assert.isFalse(
        open(owner, lampId('RECENT'), quantity).isSuccess,
        'Quantity: ' + quantity
      );
    }
    for (String item : new List<String>{ '0', '3', 'lamp', null }) {
      Assert.isFalse(check(owner, num, item, '1').isSuccess, 'Item: ' + item);
    }
    for (String contact : new List<String>{ null, '', 'not-an-id' }) {
      Assert.isFalse(getOrder(contact, num).isSuccess);
      Assert.isFalse(check(contact, num, '1', '1').isSuccess);
      Assert.isFalse(open(contact, lampId('RECENT'), '1').isSuccess);
      Assert.isFalse(returns(contact, 'all').isSuccess);
      Assert.isFalse(orders(contact).isSuccess);
    }
    Assert.isFalse(open(owner, 'not-an-id', '1').isSuccess);
    Assert.isFalse(getOrder(owner, null).isSuccess);
    Assert.areEqual(0, [SELECT COUNT() FROM Case]);
  }

  @isTest
  static void missingPolicyStopsReturns() {
    RT_ReturnRules.policyName = 'DoesNotExist';
    Id owner = contactId('Owner');
    Assert.isFalse(getOrder(owner, orderNumber('RECENT')).isSuccess);
    Assert.isFalse(orders(owner).isSuccess);
    RT_OpenReturn.Result res = open(owner, lampId('RECENT'), '1');
    Assert.isFalse(res.isSuccess);
    Assert.areEqual(RT_ReturnRules.TRY_LATER, res.errorMessage);
    Assert.areEqual(0, [SELECT COUNT() FROM Case]);
  }

  @isTest
  static void statusShowsPublishedCommentsOnly() {
    usePolicy();
    Id owner = contactId('Owner');
    String num = open(owner, lampId('RECENT'), '1').returnNumber;
    Id caseId = [SELECT Id FROM Case].Id;
    insert new List<CaseComment>{
      new CaseComment(
        ParentId = caseId,
        CommentBody = 'Label is on its way.',
        IsPublished = true
      ),
      new CaseComment(
        ParentId = caseId,
        CommentBody = 'INTERNAL ONLY',
        IsPublished = false
      )
    };
    // An ordinary case of the same customer is not a return.
    insert new Case(Subject = 'Portal error', ContactId = owner);
    RT_MyReturns.Result one = returns(owner, num);
    Assert.isTrue(one.isSuccess, one.errorMessage);
    Assert.isTrue(one.returns.contains('Desk Lamp'), one.returns);
    Assert.isTrue(one.returns.contains('Label is on its way.'));
    Assert.isFalse(one.returns.contains('INTERNAL ONLY'));
    Assert.isTrue(one.returns.contains('does not say whether a refund'));
    Assert.areEqual(one.returns, returns(owner, 'All').returns);
    String ordinary = [
      SELECT CaseNumber
      FROM Case
      WHERE Subject = 'Portal error'
    ]
    .CaseNumber;
    Assert.isFalse(returns(owner, ordinary).isSuccess);
  }

  @isTest
  static void ordersAndPolicyAreListed() {
    usePolicy();
    RT_MyOrders.Result res = orders(contactId('Owner'));
    Assert.isTrue(res.isSuccess, res.errorMessage);
    Assert.isTrue(res.orders.contains(orderNumber('RECENT')), res.orders);
    Assert.isTrue(res.policy.contains('within 30 days'), res.policy);
    Assert.isTrue(res.policy.contains('Final Sale, gift card'), res.policy);
    Assert.isTrue(res.policy.contains('Keep the box.'), res.policy);
  }

  @isTest
  static void packagedPolicyRecordIsComplete() {
    Assert.isTrue(orders(contactId('Owner')).isSuccess);
  }
}
