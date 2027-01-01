/**
 * One change a verified customer asks for. Used both to show the change and to
 * save it, so the rules are the same each time. It never changes an order: it only
 * opens a case for a person. See OM_Orders for access control.
 */
public without sharing class OM_ChangeRequest {
  private static final String ADDRESS = 'address';
  private static final String QUANTITY = 'quantity';
  private static final String CANCEL = 'cancel';
  private static final Map<String, String> LABELS = new Map<String, String>{
    ADDRESS => 'Change the delivery address',
    QUANTITY => 'Change a quantity',
    CANCEL => 'Cancel the order'
  };
  private static final Integer MAX_QUANTITY = 9999;
  private static final Integer MIN_ADDRESS = 10;
  private static final Integer MIN_ADDRESS_WORDS = 4;
  private static final Integer MAX_ADDRESS = 255;
  private static final Integer MAX_REASON = 500;
  private static final String PAYMENT_NUMBER = '(?<!\\d)\\d(?:[ -]?\\d){12,18}(?!\\d)';

  /** Carries a message that is safe to show to the customer. */
  public class RequestException extends Exception {
  }

  private Id contactId;
  private Order item;
  private OrderItem product;
  private String changeType;
  private String details;
  private String reason;

  /**
   * Checks a request against the order as it is now.
   * @param request What the customer asked for
   * @throws RequestException with a customer-safe message when a rule is not met
   */
  public OM_ChangeRequest(OM_CheckChange.Request request) {
    contactId = OM_GetOrder.toContactId(request.contactId);
    item = OM_Orders.find(contactId, request.orderNumber);
    if (item == null) {
      throw new RequestException(OM_Orders.NOT_FOUND);
    }
    changeType = tidy(request.changeType).toLowerCase();
    if (!LABELS.containsKey(changeType)) {
      throw new RequestException(
        'You can ask for another delivery address, another quantity, or to cancel the order.'
      );
    }
    if (!isAllowed()) {
      throw new RequestException(
        'This can no longer be requested here for this order. A person can help.'
      );
    }
    if (changeType == ADDRESS) {
      details = 'New address: ' + readAddress(request.newAddress);
    } else if (changeType == QUANTITY) {
      details = readQuantity(request.itemNumber, request.newQuantity);
    }
    reason = hidePayment(tidy(request.reason)).abbreviate(MAX_REASON);
    checkOpenRequests();
  }

  /**
   * Words the request for the customer to agree to.
   * @return Exactly what will be saved
   */
  public String summarize() {
    List<String> lines = new List<String>{
      'Order: ' + item.OrderNumber,
      'Request: ' + LABELS.get(changeType)
    };
    if (details != null) {
      lines.add(details);
    }
    lines.add('Reason: ' + (reason == '' ? 'Not given' : reason));
    return String.join(lines, '\n');
  }

  /**
   * Opens the case for a person. Call it only after a clear yes.
   * @return Number of the new case
   */
  public String save() {
    Case request = new Case(
      ContactId = contactId,
      Subject = LABELS.get(changeType) + ': order ' + item.OrderNumber,
      Description = summarize() +
        '\n\nRequested through the AI agent. The order has not been changed, and nothing was promised.',
      Order_Change_Type__c = LABELS.get(changeType),
      Order_Change_Order__c = item.Id,
      Order_Change_Product__c = product?.Id
    );
    Database.DMLOptions options = new Database.DMLOptions();
    // Hand the case to a person through the org's active assignment rule.
    options.assignmentRuleHeader.useDefaultRule = true;
    options.emailHeader.triggerAutoResponseEmail = false;
    Database.insert(request, options, AccessLevel.SYSTEM_MODE);
    return [
      SELECT CaseNumber
      FROM Case
      WHERE Id = :request.Id
      WITH SYSTEM_MODE
    ]
    .CaseNumber;
  }

  private Boolean isAllowed() {
    OM_Order_Stage__mdt stage = OM_Orders.stageOf(item);
    if (stage == null) {
      return false;
    }
    if (changeType == ADDRESS) {
      return stage.Allow_Address_Change__c;
    }
    return changeType == QUANTITY
      ? stage.Allow_Quantity_Change__c
      : stage.Allow_Cancellation__c;
  }

  private String readAddress(String raw) {
    String address = hidePayment(tidy(raw));
    // A street alone, such as "12 Example Lane", is not enough to deliver to.
    Boolean isStreetOnly =
      !address.contains(',') && address.split(' ').size() < MIN_ADDRESS_WORDS;
    if (
      isStreetOnly ||
      address.length() < MIN_ADDRESS ||
      address.length() > MAX_ADDRESS
    ) {
      throw new RequestException(
        'Give the complete new address: street, town, postal code and country.'
      );
    }
    return address;
  }

  private String readQuantity(String rawItem, String rawQuantity) {
    Integer position = toWholeNumber(rawItem);
    if (position == null || position < 1 || position > item.OrderItems.size()) {
      throw new RequestException('Say which product of this order you mean.');
    }
    product = item.OrderItems[position - 1];
    Integer wanted = toWholeNumber(rawQuantity);
    if (wanted == null || wanted > MAX_QUANTITY) {
      throw new RequestException(
        'The new quantity must be a whole number from 0 to ' +
          MAX_QUANTITY +
          '.'
      );
    }
    if (wanted == product.Quantity) {
      throw new RequestException('The order already has that quantity.');
    }
    return 'Product: ' +
      product.Product2.Name +
      ' (number ' +
      position +
      ' in the order)\nQuantity now: ' +
      OM_Orders.formatNumber(product.Quantity) +
      '\nNew quantity: ' +
      wanted +
      (wanted == 0 ? ' (remove this product)' : '');
  }

  private void checkOpenRequests() {
    for (Case open : [
      SELECT CaseNumber, Order_Change_Type__c, Order_Change_Product__c
      FROM Case
      WHERE
        Order_Change_Order__c = :item.Id
        AND ContactId = :contactId
        AND Order_Change_Type__c != NULL
        AND IsClosed = FALSE
      WITH SYSTEM_MODE
      ORDER BY CaseNumber
      LIMIT 200
    ]) {
      Boolean isSame =
        open.Order_Change_Type__c == LABELS.get(changeType) &&
        open.Order_Change_Product__c == product?.Id;
      if (isSame || open.Order_Change_Type__c == LABELS.get(CANCEL)) {
        throw new RequestException(
          'Request ' +
            open.CaseNumber +
            ' for this order is still open (' +
            open.Order_Change_Type__c.toLowerCase() +
            '). A person can change it for you.'
        );
      }
    }
  }

  private static Integer toWholeNumber(String raw) {
    String text = tidy(raw);
    return Pattern.matches('\\d{1,6}', text) ? Integer.valueOf(text) : null;
  }

  private static String tidy(String raw) {
    return raw == null ? '' : raw.replaceAll('\\s+', ' ').trim();
  }

  private static String hidePayment(String text) {
    return text.replaceAll(PAYMENT_NUMBER, '[number removed]');
  }
}
