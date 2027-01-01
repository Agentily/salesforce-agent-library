/**
 * Shows one order of the verified customer and which of its products can still
 * be returned. Read-only. See RT_ReturnRules for the rules and access control.
 */
public without sharing class RT_GetOrder {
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
  }

  public class Result {
    @InvocableVariable(
      label='Order Details'
      description='Numbered products, each with whether it can be returned'
    )
    public String orderDetails;
    @InvocableVariable(
      label='Is Success'
      description='Whether the order was found for this customer'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when no order is returned'
    )
    public String errorMessage;
  }

  /**
   * Show an order of the verified contact and what can be returned.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Get My Order'
    description='Show an order of the verified contact and what can be returned'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      out.add(getOrder(req));
    }
    return out;
  }

  private static Result getOrder(Request req) {
    Result res = new Result();
    res.isSuccess = false;
    res.errorMessage = RT_ReturnRules.TRY_LATER;
    try {
      Order o = RT_ReturnRules.findOrder(req.contactId, req.orderNumber);
      if (o == null) {
        res.errorMessage = RT_ReturnRules.ORDER_NOT_FOUND;
        return res;
      }
      Map<Id, Decimal> requested = RT_ReturnRules.alreadyRequested(
        new Map<Id, OrderItem>(o.OrderItems).keySet()
      );
      List<String> lines = new List<String>{
        'Order ' +
        o.OrderNumber +
        ', dated ' +
        RT_ReturnRules.formatDate(o.EffectiveDate)
      };
      Integer itemNumber = 0;
      for (OrderItem item : o.OrderItems) {
        itemNumber++;
        Decimal remaining = RT_ReturnRules.remaining(item, requested);
        String reason = RT_ReturnRules.whyNot(item, remaining);
        lines.add(
          itemNumber +
            '. ' +
            item.Product2.Name +
            ', quantity ' +
            RT_ReturnRules.formatNumber(item.Quantity) +
            ': ' +
            (reason == null
              ? 'can be returned, up to ' +
                RT_ReturnRules.formatNumber(remaining) +
                ', until ' +
                RT_ReturnRules.formatDate(RT_ReturnRules.lastDay(item))
              : 'cannot be returned, because ' + reason)
        );
      }
      if (itemNumber == 0) {
        lines.add('This order has no products.');
      }
      res.orderDetails = String.join(lines, '\n');
      res.isSuccess = true;
      res.errorMessage = '';
    } catch (Exception e) {
      // Never surface internal errors to a customer.
      System.debug(LoggingLevel.ERROR, 'RT_GetOrder: ' + e.getMessage());
    }
    return res;
  }
}
