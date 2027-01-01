/**
 * The return rules, in one place. Used by every RT_ action, so an item is judged
 * the same way when it is shown, when the return is proposed and when it is saved.
 *
 * To change the policy, edit the "Default" record of the Return Policy custom
 * metadata type in Setup. To use another start date than the order start date,
 * for example a delivery date, change windowStart().
 *
 * `without sharing` + SYSTEM_MODE: the agent user has no access to customer
 * orders or cases. The contact filter in each query is the access control. Do not
 * remove it, and always pass the contact Id from the verified session.
 */
public without sharing class RT_ReturnRules {
  public static final String TRY_LATER = 'This could not be done right now.';
  public static final String ORDER_NOT_FOUND = 'No order with that number was found for you.';

  @TestVisible
  private static RT_Return_Policy__mdt cachedPolicy;
  @TestVisible
  private static String policyName = 'Default';

  public class RulesException extends Exception {
  }

  private static RT_Return_Policy__mdt policy() {
    if (cachedPolicy == null) {
      // A query, because getInstance() cuts long text to 255 characters.
      List<RT_Return_Policy__mdt> found = [
        SELECT Window_Days__c, Excluded_Product_Families__c, Customer_Note__c
        FROM RT_Return_Policy__mdt
        WHERE DeveloperName = :policyName
        WITH SYSTEM_MODE
        LIMIT 1
      ];
      // No policy means no decision. Never fall back to a guess.
      if (found.isEmpty() || found[0].Window_Days__c == null) {
        throw new RulesException('The Default return policy is missing.');
      }
      cachedPolicy = found[0];
    }
    return cachedPolicy;
  }

  /** The return policy in words, for the agent to explain. */
  public static String policyText() {
    RT_Return_Policy__mdt p = policy();
    String text =
      'A return can be requested within ' +
      p.Window_Days__c.intValue() +
      ' days of the order date.';
    if (!excludedFamilies().isEmpty()) {
      text +=
        ' These kinds of product cannot be returned: ' +
        String.join(excludedFamilies(), ', ') +
        '.';
    }
    return String.isBlank(p.Customer_Note__c)
      ? text
      : text + ' ' + p.Customer_Note__c;
  }

  private static List<String> excludedFamilies() {
    List<String> families = new List<String>();
    String raw = policy().Excluded_Product_Families__c;
    if (raw != null) {
      for (String family : raw.split(';')) {
        if (String.isNotBlank(family)) {
          families.add(family.trim());
        }
      }
    }
    return families;
  }

  /** The order placed by this contact, or null. "Not found" and "not yours" look the same. */
  public static Order findOrder(String contactId, String orderNumber) {
    if (String.isBlank(contactId) || String.isBlank(orderNumber)) {
      return null;
    }
    Id verifiedContact = (Id) contactId;
    List<Order> orders = [
      SELECT
        OrderNumber,
        EffectiveDate,
        StatusCode,
        (
          SELECT
            Quantity,
            Product2.Name,
            Product2.Family,
            Order.EffectiveDate,
            Order.StatusCode,
            Order.OrderNumber
          FROM OrderItems
          ORDER BY OrderItemNumber, Id
          LIMIT 100
        )
      FROM Order
      WHERE
        OrderNumber IN :numberForms(orderNumber)
        AND BillToContactId = :verifiedContact
        AND IsReductionOrder = FALSE
      WITH SYSTEM_MODE
      LIMIT 1
    ];
    return orders.isEmpty() ? null : orders[0];
  }

  /** Customers often leave out leading zeros or type a # sign. */
  public static Set<String> numberForms(String raw) {
    String ref = raw.trim().removeStart('#').trim();
    Set<String> forms = new Set<String>{ ref };
    if (ref.isNumeric()) {
      forms.add(ref.leftPad(8, '0'));
    }
    return forms;
  }

  /** Units of each order product that already have a return request, open or closed. */
  public static Map<Id, Decimal> alreadyRequested(Set<Id> orderItemIds) {
    Map<Id, Decimal> requested = new Map<Id, Decimal>();
    for (Case c : [
      SELECT Return_Order_Product__c, Return_Quantity__c
      FROM Case
      WHERE
        Return_Order_Product__c IN :orderItemIds
        AND Return_Quantity__c != NULL
      WITH SYSTEM_MODE
    ]) {
      Decimal soFar = requested.get(c.Return_Order_Product__c);
      requested.put(
        c.Return_Order_Product__c,
        (soFar == null ? 0 : soFar) + c.Return_Quantity__c
      );
    }
    return requested;
  }

  /** Why this order product cannot be returned, or null if it can. */
  public static String whyNot(OrderItem item, Decimal remaining) {
    if (item.Order.StatusCode != 'Activated') {
      return 'the order is not active';
    }
    if (windowStart(item) > Date.today()) {
      return 'the order has not started yet';
    }
    if (lastDay(item) < Date.today()) {
      return 'the return period ended on ' + formatDate(lastDay(item));
    }
    for (String family : excludedFamilies()) {
      if (family.equalsIgnoreCase(item.Product2.Family)) {
        return 'this kind of product cannot be returned';
      }
    }
    if (remaining <= 0) {
      return 'a return has already been requested for it';
    }
    return null;
  }

  private static Date windowStart(OrderItem item) {
    return item.Order.EffectiveDate;
  }

  /** Last day on which this item can be returned. */
  public static Date lastDay(OrderItem item) {
    return windowStart(item).addDays(policy().Window_Days__c.intValue());
  }

  /** Quantity that can still be returned. */
  public static Decimal remaining(
    OrderItem item,
    Map<Id, Decimal> alreadyRequested
  ) {
    Decimal taken = alreadyRequested.get(item.Id);
    return item.Quantity - (taken == null ? 0 : taken);
  }

  /** Date for the customer, such as 5 Jan 2026. */
  public static String formatDate(Date d) {
    return DateTime.newInstance(d, Time.newInstance(12, 0, 0, 0))
      .format('d MMM yyyy');
  }

  /** Number without trailing zeros. */
  public static String formatNumber(Decimal n) {
    return n.stripTrailingZeros().toPlainString();
  }
}
