/** Tests for the Order Management agent. They set their own stages, so they pass whatever yours say. */
@isTest
private class OM_OrdersTest {
  private static final String ADDRESS = '5 Example Road, Sampletown, 12345, Exampleland';

  @TestSetup
  static void setup() {
    insert new List<Contact>{
      new Contact(LastName = 'Owner', Email = 'owner@example.com'),
      new Contact(LastName = 'Other', Email = 'other@example.com')
    };
    insert new Account(Name = 'Test Account');
    Id book = Test.getStandardPricebookId();
    Product2 lamp = new Product2(Name = 'Desk Lamp', IsActive = true);
    Product2 chair = new Product2(Name = 'Chair', IsActive = true);
    insert new List<Product2>{ lamp, chair };
    List<PricebookEntry> entries = new List<PricebookEntry>();
    for (Product2 product : new List<Product2>{ lamp, chair }) {
      entries.add(
        new PricebookEntry(
          Pricebook2Id = book,
          Product2Id = product.Id,
          UnitPrice = 10,
          IsActive = true
        )
      );
    }
    insert entries;
    makeOrder('ACTIVE', entries, true);
    makeOrder('DRAFT', entries, false);
  }

  private static void makeOrder(
    String name,
    List<PricebookEntry> entries,
    Boolean makeActive
  ) {
    Order item = new Order(
      Name = name,
      AccountId = [SELECT Id FROM Account LIMIT 1]
      .Id,
      BillToContactId = contactId('Owner'),
      EffectiveDate = Date.today().addDays(-5),
      Status = 'Draft',
      Pricebook2Id = Test.getStandardPricebookId(),
      ShippingStreet = '1 Example Street',
      ShippingCity = 'Sampletown'
    );
    insert item;
    // One insert each, so the order product numbers follow this order.
    for (PricebookEntry entry : entries) {
      insert new OrderItem(
        OrderId = item.Id,
        PricebookEntryId = entry.Id,
        Quantity = 3,
        UnitPrice = 10
      );
    }
    if (makeActive) {
      item.Status = 'Activated';
      update item;
    }
  }

  /** Activated orders allow everything; any other status has no record. */
  private static void useStages() {
    OM_Orders.cachedStages = new Map<String, OM_Order_Stage__mdt>{
      'activated' => new OM_Order_Stage__mdt(
        Status_Value__c = 'Activated',
        Customer_Text__c = 'Confirmed for you.',
        Allow_Address_Change__c = true,
        Allow_Quantity_Change__c = true,
        Allow_Cancellation__c = true
      )
    };
  }

  private static Id contactId(String lastName) {
    return [SELECT Id FROM Contact WHERE LastName = :lastName].Id;
  }

  private static String orderNumber(String name) {
    return [SELECT OrderNumber FROM Order WHERE Name = :name].OrderNumber;
  }

  private static OM_GetOrder.Result show(String contact, String num) {
    OM_GetOrder.Request request = new OM_GetOrder.Request();
    request.contactId = contact;
    request.orderNumber = num;
    return OM_GetOrder.execute(new List<OM_GetOrder.Request>{ request })[0];
  }

  private static OM_CheckChange.Request change(String type, String orderName) {
    OM_CheckChange.Request request = new OM_CheckChange.Request();
    request.contactId = contactId('Owner');
    request.orderNumber = orderNumber(orderName);
    request.changeType = type;
    return request;
  }

  private static OM_CheckChange.Request quantity(String item, String wanted) {
    OM_CheckChange.Request request = change('quantity', 'ACTIVE');
    request.itemNumber = item;
    request.newQuantity = wanted;
    return request;
  }

  private static OM_CheckChange.Result check(OM_CheckChange.Request request) {
    return OM_CheckChange.execute(
      new List<OM_CheckChange.Request>{ request }
    )[0];
  }

  private static OM_RequestChange.Result save(
    OM_CheckChange.Request request,
    String agreed
  ) {
    OM_RequestChange.Request saving = new OM_RequestChange.Request();
    saving.contactId = request.contactId;
    saving.orderNumber = request.orderNumber;
    saving.changeType = request.changeType;
    saving.itemNumber = request.itemNumber;
    saving.newQuantity = request.newQuantity;
    saving.newAddress = request.newAddress;
    saving.reason = request.reason;
    saving.agreedProposal = agreed;
    return OM_RequestChange.execute(
      new List<OM_RequestChange.Request>{ saving }
    )[0];
  }

  private static OM_RequestChange.Result checkAndSave(
    OM_CheckChange.Request request
  ) {
    return save(request, check(request).proposal);
  }

  private static void assertRefused(
    OM_CheckChange.Request request,
    String expected
  ) {
    OM_CheckChange.Result result = check(request);
    Assert.isFalse(result.isSuccess, 'Should be refused');
    Assert.isNull(result.proposal, 'Nothing to agree to');
    Assert.isTrue(result.errorMessage.contains(expected), result.errorMessage);
    Assert.isFalse(
      save(request, 'anything').isSuccess,
      'Saving must check the same rules'
    );
    Assert.areEqual(
      0,
      [
        SELECT COUNT()
        FROM Case
        WHERE Order_Change_Type__c != NULL AND IsClosed = FALSE
      ],
      'Nothing may be saved'
    );
  }

  @isTest
  static void shouldShowStatusAndDelivery_WhenOrderIsTheirs() {
    useStages();
    update new Order(
      Id = [SELECT Id FROM Order WHERE Name = 'ACTIVE']
      .Id,
      Carrier__c = 'Example Post',
      Tracking_Number__c = 'EX-1',
      Expected_Delivery_Date__c = Date.today().addDays(-1)
    );
    String num = '#' + orderNumber('ACTIVE').replaceFirst('^0+', '');
    OM_GetOrder.Result result = show(contactId('Owner'), num);
    Assert.isTrue(result.isSuccess, result.errorMessage);
    for (
      String expected : new List<String>{
        'Status: Confirmed for you.',
        'Carrier: Example Post',
        'Tracking number: EX-1',
        '(this date has passed)',
        'Delivery address: 1 Example Street, Sampletown',
        '1. Desk Lamp, quantity 3',
        '2. Chair, quantity 3',
        'delivery address, quantity of a product, cancel the order',
        'Change requests: none'
      }
    ) {
      Assert.isTrue(
        result.orderDetails.contains(expected),
        expected + ' not in ' + result.orderDetails
      );
    }
  }

  @isTest
  static void shouldSayDateIsAnEstimate_WhenItIsInTheFuture() {
    useStages();
    update new Order(
      Id = [SELECT Id FROM Order WHERE Name = 'ACTIVE']
      .Id,
      Expected_Delivery_Date__c = Date.today().addDays(3)
    );
    Assert.isTrue(
      show(contactId('Owner'), orderNumber('ACTIVE'))
        .orderDetails.contains('an estimate, not a promise')
    );
  }

  @isTest
  static void shouldListOrders_WhenAskedForAll() {
    useStages();
    OM_GetOrder.Result result = show(contactId('Owner'), 'All');
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Assert.isTrue(result.orderDetails.contains(orderNumber('ACTIVE')));
    Assert.isTrue(result.orderDetails.contains(orderNumber('DRAFT')));
    Assert.areEqual(
      'No orders were found for you.',
      show(contactId('Other'), 'all').errorMessage
    );
  }

  @isTest
  static void shouldRevealNothing_WhenOrderBelongsToSomeoneElse() {
    useStages();
    Id other = contactId('Other');
    OM_GetOrder.Result denied = show(other, orderNumber('ACTIVE'));
    Assert.isFalse(denied.isSuccess);
    Assert.isNull(denied.orderDetails);
    Assert.areEqual(
      show(other, '99999999').errorMessage,
      denied.errorMessage,
      'Messages must not reveal that the order exists'
    );
    OM_CheckChange.Request request = change('cancel', 'ACTIVE');
    request.contactId = other;
    assertRefused(request, 'No order with that number');
  }

  @isTest
  static void shouldFailSafely_WhenContactIdIsNotValid() {
    useStages();
    for (
      String bad : new List<String>{
        null,
        '',
        'None',
        [SELECT Id FROM Account LIMIT 1]
        .Id
      }
    ) {
      Assert.areEqual(
        OM_Orders.TRY_LATER,
        show(bad, 'all').errorMessage,
        'Not a contact Id: ' + bad
      );
      OM_CheckChange.Request request = change('cancel', 'ACTIVE');
      request.contactId = bad;
      assertRefused(request, 'No order with that number');
    }
  }

  @isTest
  static void shouldOpenCase_WhenCancellationIsAgreed() {
    useStages();
    OM_CheckChange.Request request = change('Cancel', 'ACTIVE');
    request.reason = 'Ordered twice, card 4111 1111 1111 1111';
    OM_CheckChange.Result proposal = check(request);
    Assert.areEqual(
      'Order: ' +
        request.orderNumber +
        '\nRequest: Cancel the order\nReason: Ordered twice, card [number removed]',
      proposal.proposal
    );
    OM_RequestChange.Result result = save(request, proposal.proposal);
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Case saved = [
      SELECT CaseNumber, ContactId, Description, Order_Change_Order__r.Name
      FROM Case
      WHERE Order_Change_Type__c = 'Cancel the order'
    ];
    Assert.areEqual(saved.CaseNumber, result.requestNumber);
    Assert.areEqual(request.contactId, saved.ContactId);
    Assert.areEqual('ACTIVE', saved.Order_Change_Order__r.Name);
    Assert.isTrue(saved.Description.startsWith(proposal.proposal));
    Assert.areEqual(
      'Activated',
      [SELECT Status FROM Order WHERE Name = 'ACTIVE'].Status,
      'The order itself must not change'
    );
  }

  @isTest
  static void shouldOpenCase_WhenAddressIsComplete() {
    useStages();
    OM_CheckChange.Request request = change('address', 'ACTIVE');
    request.newAddress = ' 5 Example Road,\nSampletown, 12345, Exampleland ';
    OM_CheckChange.Result proposal = check(request);
    Assert.isTrue(
      proposal.proposal.contains(
        'New address: ' + ADDRESS + '\nReason: Not given'
      ),
      proposal.proposal
    );
    Assert.isTrue(save(request, proposal.proposal).isSuccess);
  }

  @isTest
  static void shouldRefuse_WhenAddressIsTooShortOrTooLong() {
    useStages();
    OM_CheckChange.Request request = change('address', 'ACTIVE');
    for (
      String bad : new List<String>{
        null,
        'Main St',
        '12 Example Lane',
        'x'.repeat(256)
      }
    ) {
      request.newAddress = bad;
      assertRefused(request, 'complete new address');
    }
  }

  @isTest
  static void shouldOpenOneCasePerProduct_WhenQuantityChanges() {
    useStages();
    OM_CheckChange.Request lamp = quantity('1', '2');
    Assert.isTrue(
      check(lamp)
        .proposal.contains(
          'Product: Desk Lamp (number 1 in the order)\nQuantity now: 3\nNew quantity: 2'
        )
    );
    Assert.isTrue(checkAndSave(lamp).isSuccess);
    OM_CheckChange.Request chair = quantity('2', '0');
    Assert.isTrue(check(chair).proposal.contains('0 (remove this product)'));
    Assert.isTrue(checkAndSave(chair).isSuccess);
    Assert.areEqual(
      2,
      [
        SELECT COUNT()
        FROM Case
        WHERE Order_Change_Product__c != NULL
      ]
    );
  }

  @isTest
  static void shouldRefuse_WhenQuantityOrProductIsWrong() {
    useStages();
    assertRefused(quantity('1', '3'), 'already has that quantity');
    for (String bad : new List<String>{ null, '-1', '1.5', 'two', '10000' }) {
      assertRefused(quantity('1', bad), 'whole number');
    }
    for (String bad : new List<String>{ null, '0', '3', 'lamp' }) {
      assertRefused(quantity(bad, '1'), 'which product');
    }
  }

  @isTest
  static void shouldRefuse_WhenChangeIsUnknownOrNotAllowed() {
    useStages();
    assertRefused(change('discount', 'ACTIVE'), 'You can ask for');
    assertRefused(change(null, 'ACTIVE'), 'You can ask for');
    assertRefused(change('cancel', 'DRAFT'), 'can no longer be requested');
    OM_Order_Stage__mdt stage = OM_Orders.cachedStages.get('activated');
    stage.Allow_Address_Change__c = false;
    stage.Allow_Quantity_Change__c = false;
    stage.Allow_Cancellation__c = false;
    for (String type : new List<String>{ 'address', 'quantity', 'cancel' }) {
      assertRefused(change(type, 'ACTIVE'), 'can no longer be requested');
    }
    String details = show(contactId('Owner'), orderNumber('ACTIVE'))
      .orderDetails;
    Assert.isTrue(details.contains('none here. A person can help.'), details);
  }

  @isTest
  static void shouldHideStatus_WhenNoStageIsSetUp() {
    useStages();
    String details = show(contactId('Owner'), orderNumber('DRAFT'))
      .orderDetails;
    Assert.isTrue(details.contains('can\'t be shown here'), details);
    Assert.isFalse(details.contains('Draft'), details);
  }

  @isTest
  static void shouldRefuseSecondRequest_WhenOneIsOpen() {
    useStages();
    OM_CheckChange.Request cancel = change('cancel', 'ACTIVE');
    String agreed = check(cancel).proposal;
    String num = save(cancel, agreed).requestNumber;
    OM_RequestChange.Result again = save(cancel, agreed);
    Assert.isFalse(again.isSuccess, 'The same yes must not save twice');
    Assert.isTrue(again.errorMessage.contains(num), again.errorMessage);
    Assert.isTrue(
      check(quantity('1', '2')).errorMessage.contains(num),
      'No other change while a cancellation is open'
    );
    update new Case(
      Id = [SELECT Id FROM Case WHERE CaseNumber = :num]
      .Id,
      Status = [SELECT ApiName FROM CaseStatus WHERE IsClosed = TRUE LIMIT 1]
      .ApiName
    );
    Assert.isTrue(check(cancel).isSuccess, 'Allowed again once it is closed');
  }

  @isTest
  static void shouldRefuseSave_WhenOrderChangedAfterTheYes() {
    useStages();
    OM_CheckChange.Request request = quantity('1', '2');
    String agreed = check(request).proposal;
    OM_RequestChange.Result result = save(
      request,
      agreed.replace('Quantity now: 3', 'Quantity now: 4')
    );
    Assert.isFalse(result.isSuccess);
    Assert.isTrue(result.errorMessage.contains('changed since'));
    Assert.areEqual(0, [SELECT COUNT() FROM Case]);
  }

  @isTest
  static void shouldShowOnlyPublishedUpdates_WhenRequestHasComments() {
    useStages();
    String num = checkAndSave(change('cancel', 'ACTIVE')).requestNumber;
    Id caseId = [SELECT Id FROM Case WHERE CaseNumber = :num].Id;
    insert new List<CaseComment>{
      new CaseComment(
        ParentId = caseId,
        CommentBody = 'We are on it',
        IsPublished = true
      ),
      new CaseComment(
        ParentId = caseId,
        CommentBody = 'Internal note',
        IsPublished = false
      )
    };
    String details = show(contactId('Owner'), 'all').orderDetails;
    Assert.isTrue(details.contains('Request ' + num), details);
    Assert.isTrue(details.contains('open, waiting for a person'), details);
    Assert.isTrue(details.contains('We are on it'), details);
    Assert.isFalse(details.contains('Internal note'), details);
    Assert.isTrue(
      show(contactId('Owner'), orderNumber('DRAFT'))
        .orderDetails.contains('Change requests: none'),
      'Another order must not show it'
    );
  }

  @isTest
  static void shouldReadPackagedStages_WhenNoneAreCached() {
    OM_Orders.cachedStages = null;
    Assert.isTrue(
      show(contactId('Owner'), orderNumber('ACTIVE')).isSuccess,
      'Real settings must be readable'
    );
    Assert.isNotNull(OM_Orders.cachedStages, 'Settings are read once');
  }
}
