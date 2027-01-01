/**
 * Lists the verified customer's recent orders and the return policy.
 * Read-only. See RT_ReturnRules for how access is limited to the contact.
 */
public without sharing class RT_MyOrders {
  private static final Integer MAX_ORDERS = 5;

  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
  }

  public class Result {
    @InvocableVariable(
      label='Orders'
      description='Recent orders of this customer'
    )
    public String orders;
    @InvocableVariable(
      label='Policy'
      description='Return policy in plain words'
    )
    public String policy;
    @InvocableVariable(
      label='Is Success'
      description='Whether the search worked, even if it found no orders'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when the search failed'
    )
    public String errorMessage;
  }

  /**
   * List recent orders of the verified contact, and the return policy.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Get My Orders'
    description='List recent orders of the verified contact, and the return policy'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      out.add(getOrders(req));
    }
    return out;
  }

  private static Result getOrders(Request req) {
    Result res = new Result();
    res.isSuccess = false;
    res.errorMessage = RT_ReturnRules.TRY_LATER;
    if (String.isBlank(req.contactId)) {
      return res;
    }
    try {
      Id verifiedContact = (Id) req.contactId;
      List<String> lines = new List<String>();
      for (Order o : [
        SELECT
          OrderNumber,
          EffectiveDate,
          (
            SELECT Product2.Name
            FROM OrderItems
            ORDER BY OrderItemNumber, Id
            LIMIT 3
          )
        FROM Order
        WHERE BillToContactId = :verifiedContact AND IsReductionOrder = FALSE
        WITH SYSTEM_MODE
        ORDER BY EffectiveDate DESC, OrderNumber DESC
        LIMIT :MAX_ORDERS
      ]) {
        List<String> products = new List<String>();
        for (OrderItem item : o.OrderItems) {
          products.add(item.Product2.Name);
        }
        lines.add(
          '- Order ' +
            o.OrderNumber +
            ', ' +
            RT_ReturnRules.formatDate(o.EffectiveDate) +
            (products.isEmpty()
              ? ''
              : ', includes: ' + String.join(products, '; '))
        );
      }
      res.orders = lines.isEmpty()
        ? 'No orders found for this customer.'
        : 'Up to ' +
          MAX_ORDERS +
          ' most recent orders:\n' +
          String.join(lines, '\n');
      res.policy = RT_ReturnRules.policyText();
      res.isSuccess = true;
      res.errorMessage = '';
    } catch (Exception e) {
      // Never surface internal errors to a customer.
      System.debug(LoggingLevel.ERROR, 'RT_MyOrders: ' + e.getMessage());
    }
    return res;
  }
}
