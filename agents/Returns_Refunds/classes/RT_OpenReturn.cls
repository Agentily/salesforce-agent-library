/**
 * Opens a return request as a case for a person to review. The only write in this
 * agent. It never approves a return, creates a credit or pays a refund.
 *
 * Every rule is checked again here, with the order product locked, so the same
 * units cannot be returned twice. See RT_ReturnRules for access control.
 */
public without sharing class RT_OpenReturn {
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Order Product Id'
      description='Id returned by Check My Return, never from the customer'
      required=true
    )
    public String orderItemId;
    @InvocableVariable(
      label='Quantity'
      description='Quantity the customer agreed to'
      required=true
    )
    public String quantity;
    @InvocableVariable(
      label='Reason'
      description='Reason the customer agreed to'
    )
    public String reason;
  }

  public class Result {
    @InvocableVariable(
      label='Return Number'
      description='Case number of the new return request'
    )
    public String returnNumber;
    @InvocableVariable(
      label='Is Success'
      description='Whether the return request was opened'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when it was not'
    )
    public String errorMessage;
  }

  /**
   * Open a return request for the verified contact. Only after a clear yes.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Open My Return'
    description='Open a return request for the verified contact. Only after a clear yes.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      out.add(open(req));
    }
    return out;
  }

  private static Result open(Request req) {
    Result res = new Result();
    res.isSuccess = false;
    res.errorMessage = RT_ReturnRules.TRY_LATER;
    if (String.isBlank(req.contactId) || String.isBlank(req.orderItemId)) {
      return res;
    }
    try {
      Id verifiedContact = (Id) req.contactId;
      Id itemId = (Id) req.orderItemId;
      List<OrderItem> items = [
        SELECT
          Quantity,
          Product2.Name,
          Product2.Family,
          Order.EffectiveDate,
          Order.StatusCode,
          Order.OrderNumber
        FROM OrderItem
        WHERE
          Id = :itemId
          AND Order.BillToContactId = :verifiedContact
          AND Order.IsReductionOrder = FALSE
        WITH SYSTEM_MODE
        FOR UPDATE
      ];
      if (items.isEmpty()) {
        res.errorMessage = RT_ReturnRules.ORDER_NOT_FOUND;
        return res;
      }
      OrderItem item = items[0];
      Decimal remaining = RT_ReturnRules.remaining(
        item,
        RT_ReturnRules.alreadyRequested(new Set<Id>{ item.Id })
      );
      Decimal quantity = RT_CheckReturn.parseQuantity(req.quantity);
      String reason = RT_ReturnRules.whyNot(item, remaining);
      if (reason != null || quantity == null || quantity > remaining) {
        res.errorMessage = reason != null
          ? 'This product cannot be returned, because ' + reason + '.'
          : 'That quantity can no longer be returned.';
        return res;
      }
      Case c = new Case(
        ContactId = verifiedContact,
        Subject = 'Return request: order ' + item.Order.OrderNumber,
        Description = 'Order: ' +
          item.Order.OrderNumber +
          '\nProduct: ' +
          item.Product2.Name +
          '\nQuantity: ' +
          RT_ReturnRules.formatNumber(quantity) +
          '\nReason given by the customer: ' +
          (String.isBlank(req.reason)
            ? 'Not given'
            : req.reason.abbreviate(2000)) +
          '\n\nRequested through the AI agent. No refund has been approved or promised.',
        Return_Order_Product__c = item.Id,
        Return_Quantity__c = quantity
      );
      Database.DMLOptions options = new Database.DMLOptions();
      // Hand the case to a person through the org's active assignment rule.
      options.assignmentRuleHeader.useDefaultRule = true;
      options.emailHeader.triggerAutoResponseEmail = false;
      Database.insert(c, options, AccessLevel.SYSTEM_MODE);
      res.returnNumber = [
        SELECT CaseNumber
        FROM Case
        WHERE Id = :c.Id
        WITH SYSTEM_MODE
      ]
      .CaseNumber;
      res.isSuccess = true;
      res.errorMessage = '';
    } catch (Exception e) {
      // Never surface internal errors to a customer.
      System.debug(LoggingLevel.ERROR, 'RT_OpenReturn: ' + e.getMessage());
    }
    return res;
  }
}
