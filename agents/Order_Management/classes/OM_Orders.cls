/**
 * Finds the orders of a verified contact and words them for the customer.
 *
 * `without sharing` + SYSTEM_MODE: the agent user has no access to customer
 * orders or cases. The contact filter in each query is the access control. Do not
 * remove it, and always pass the contact Id from the verified session.
 */
public without sharing class OM_Orders {
  public static final String TRY_LATER = 'This could not be done right now.';
  public static final String NOT_FOUND = 'No order with that number was found for you.';
  private static final Integer MAX_ORDERS = 5;
  private static final Integer MAX_ITEMS = 50;

  @TestVisible
  private static Map<String, OM_Order_Stage__mdt> cachedStages;

  /**
   * Finds one order.
   * @param contactId Verified contact
   * @param orderNumber Number the customer gave; a # sign or missing zeros are fine
   * @return The order with its products, or null. "Not found" and "not yours" look the same
   */
  public static Order find(Id contactId, String orderNumber) {
    if (contactId == null || String.isBlank(orderNumber)) {
      return null;
    }
    List<Order> orders = [
      SELECT
        OrderNumber,
        Status,
        EffectiveDate,
        ShippingStreet,
        ShippingCity,
        ShippingState,
        ShippingPostalCode,
        ShippingCountry,
        Carrier__c,
        Tracking_Number__c,
        Expected_Delivery_Date__c,
        (
          SELECT Quantity, Product2.Name
          FROM OrderItems
          ORDER BY OrderItemNumber, Id
          LIMIT :MAX_ITEMS
        )
      FROM Order
      WHERE
        OrderNumber IN :numberForms(orderNumber)
        AND BillToContactId = :contactId
        AND IsReductionOrder = FALSE
      WITH SYSTEM_MODE
      LIMIT 1
    ];
    return orders.isEmpty() ? null : orders[0];
  }

  /**
   * Lists the newest orders, one line each.
   * @param contactId Verified contact
   * @return The list, or null when there are no orders
   */
  public static String listRecent(Id contactId) {
    List<String> lines = new List<String>();
    for (Order item : [
      SELECT OrderNumber, Status, EffectiveDate
      FROM Order
      WHERE BillToContactId = :contactId AND IsReductionOrder = FALSE
      WITH SYSTEM_MODE
      ORDER BY EffectiveDate DESC, OrderNumber DESC
      LIMIT :MAX_ORDERS
    ]) {
      lines.add(
        'Order ' +
          item.OrderNumber +
          ', placed ' +
          formatDate(item.EffectiveDate) +
          ': ' +
          describeStatus(item)
      );
    }
    return lines.isEmpty()
      ? null
      : 'Newest orders, at most ' +
        MAX_ORDERS +
        ':\n' +
        String.join(lines, '\n');
  }

  /**
   * Describes one order in full.
   * @param item Order from find()
   * @return Status, delivery, products and the changes that can be requested
   */
  public static String describe(Order item) {
    List<String> lines = new List<String>{
      'Order: ' + item.OrderNumber,
      'Placed: ' + formatDate(item.EffectiveDate),
      'Status: ' + describeStatus(item),
      'Expected delivery: ' + describeDelivery(item.Expected_Delivery_Date__c),
      'Carrier: ' + (item.Carrier__c ?? 'not recorded'),
      'Tracking number: ' + (item.Tracking_Number__c ?? 'not recorded'),
      'Delivery address: ' + describeAddress(item),
      'Products:'
    };
    Integer position = 0;
    for (OrderItem product : item.OrderItems) {
      position++;
      lines.add(
        position +
          '. ' +
          product.Product2.Name +
          ', quantity ' +
          formatNumber(product.Quantity)
      );
    }
    if (position == 0) {
      lines.add('none recorded');
    }
    lines.add('Changes the customer can ask for: ' + describeChanges(item));
    return String.join(lines, '\n');
  }

  /**
   * Gives the settings for the status of an order.
   * @param item Order with its Status
   * @return The Order Stage record, or null when none is set up
   */
  public static OM_Order_Stage__mdt stageOf(Order item) {
    if (cachedStages == null) {
      cachedStages = new Map<String, OM_Order_Stage__mdt>();
      for (OM_Order_Stage__mdt stage : [
        SELECT
          Status_Value__c,
          Customer_Text__c,
          Allow_Address_Change__c,
          Allow_Quantity_Change__c,
          Allow_Cancellation__c
        FROM OM_Order_Stage__mdt
        WITH SYSTEM_MODE
        ORDER BY DeveloperName
        LIMIT 200
      ]) {
        cachedStages.put(stage.Status_Value__c.trim().toLowerCase(), stage);
      }
    }
    return item.Status == null
      ? null
      : cachedStages.get(item.Status.trim().toLowerCase());
  }

  /**
   * Accepts a number without leading zeros or with a # sign.
   * @param raw Text from the customer
   * @return The ways this number may be stored
   */
  public static Set<String> numberForms(String raw) {
    String ref = raw.trim().removeStart('#').trim();
    Set<String> forms = new Set<String>{ ref };
    if (ref.isNumeric()) {
      forms.add(ref.leftPad(8, '0'));
    }
    return forms;
  }

  /**
   * Writes a date such as 5 Jan 2027.
   * @param day Date to write
   * @return The text, the same in every locale
   */
  public static String formatDate(Date day) {
    return Datetime.newInstance(day, Time.newInstance(12, 0, 0, 0))
      .format('d MMM yyyy');
  }

  /**
   * Writes a number without trailing zeros.
   * @param value Number to write
   * @return The text
   */
  public static String formatNumber(Decimal value) {
    return value.stripTrailingZeros().toPlainString();
  }

  private static String describeStatus(Order item) {
    return stageOf(item)?.Customer_Text__c ??
      'The status can\'t be shown here. A person can help.';
  }

  private static String describeDelivery(Date expected) {
    if (expected == null) {
      return 'no date recorded';
    }
    return formatDate(expected) +
      (expected < Date.today()
        ? ' (this date has passed)'
        : ' (an estimate, not a promise)');
  }

  private static String describeAddress(Order item) {
    List<String> parts = new List<String>();
    for (
      String part : new List<String>{
        item.ShippingStreet,
        item.ShippingCity,
        item.ShippingState,
        item.ShippingPostalCode,
        item.ShippingCountry
      }
    ) {
      if (String.isNotBlank(part)) {
        parts.add(part.replaceAll('\\s+', ' ').trim());
      }
    }
    return parts.isEmpty() ? 'not recorded' : String.join(parts, ', ');
  }

  private static String describeChanges(Order item) {
    OM_Order_Stage__mdt stage = stageOf(item);
    List<String> allowed = new List<String>();
    if (stage?.Allow_Address_Change__c == true) {
      allowed.add('delivery address');
    }
    if (stage?.Allow_Quantity_Change__c == true) {
      allowed.add('quantity of a product');
    }
    if (stage?.Allow_Cancellation__c == true) {
      allowed.add('cancel the order');
    }
    return allowed.isEmpty()
      ? 'none here. A person can help.'
      : String.join(allowed, ', ');
  }
}
