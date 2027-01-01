/**
 * Checks one proposed return and words the proposal the customer is asked to
 * agree to. Read-only. See RT_ReturnRules for the rules and access control.
 */
public without sharing class RT_CheckReturn {
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Order Number'
      description='Order number given by the customer'
      required=true
    )
    public String orderNumber;
    @InvocableVariable(
      label='Item Number'
      description='Position of the product in the order, as listed by Get My Order'
      required=true
    )
    public String itemNumber;
    @InvocableVariable(
      label='Quantity'
      description='How many units to return'
      required=true
    )
    public String quantity;
    @InvocableVariable(
      label='Reason'
      description='Why the customer wants to return it'
    )
    public String reason;
  }

  public class Result {
    @InvocableVariable(
      label='Proposal'
      description='The return, worded for the customer to agree to'
    )
    public String proposal;
    @InvocableVariable(
      label='Order Product Id'
      description='Internal Id used to save this exact return'
    )
    public String orderItemId;
    @InvocableVariable(
      label='Is Success'
      description='Whether this return can be requested'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when it cannot'
    )
    public String errorMessage;
  }

  /**
   * Check whether a product of the verified contact can be returned.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Check My Return'
    description='Check whether a product of the verified contact can be returned'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      out.add(check(req));
    }
    return out;
  }

  private static Result check(Request req) {
    Result res = new Result();
    res.isSuccess = false;
    res.errorMessage = RT_ReturnRules.TRY_LATER;
    try {
      Order o = RT_ReturnRules.findOrder(req.contactId, req.orderNumber);
      if (o == null) {
        res.errorMessage = RT_ReturnRules.ORDER_NOT_FOUND;
        return res;
      }
      String position = req.itemNumber == null ? '' : req.itemNumber.trim();
      Integer index = position.isNumeric() && position.length() < 5
        ? Integer.valueOf(position)
        : 0;
      if (index < 1 || index > o.OrderItems.size()) {
        res.errorMessage = 'That product is not on this order.';
        return res;
      }
      OrderItem item = o.OrderItems[index - 1];
      Decimal remaining = RT_ReturnRules.remaining(
        item,
        RT_ReturnRules.alreadyRequested(new Set<Id>{ item.Id })
      );
      String reason = RT_ReturnRules.whyNot(item, remaining);
      if (reason != null) {
        res.errorMessage =
          item.Product2.Name +
          ' cannot be returned, because ' +
          reason +
          '.';
        return res;
      }
      Decimal quantity = parseQuantity(req.quantity);
      if (quantity == null || quantity > remaining) {
        res.errorMessage =
          'The quantity must be between 1 and ' +
          RT_ReturnRules.formatNumber(remaining) +
          '.';
        return res;
      }
      res.orderItemId = item.Id;
      res.proposal =
        'Order: ' +
        o.OrderNumber +
        '\nProduct: ' +
        item.Product2.Name +
        '\nQuantity: ' +
        RT_ReturnRules.formatNumber(quantity) +
        '\nReason: ' +
        (String.isBlank(req.reason) ? 'Not given' : req.reason);
      res.isSuccess = true;
      res.errorMessage = '';
    } catch (Exception e) {
      // Never surface internal errors to a customer.
      System.debug(LoggingLevel.ERROR, 'RT_CheckReturn: ' + e.getMessage());
    }
    return res;
  }

  /** A whole number above zero, or null. */
  public static Decimal parseQuantity(String raw) {
    try {
      Decimal quantity = Decimal.valueOf(raw.trim());
      return quantity > 0 &&
        quantity == quantity.setScale(0, RoundingMode.DOWN)
        ? quantity
        : null;
    } catch (Exception e) {
      return null;
    }
  }
}
