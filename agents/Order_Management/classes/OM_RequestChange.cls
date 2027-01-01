/**
 * Opens a change request as a case for a person. The only write in this agent,
 * apart from the identity check. It never changes or cancels an order.
 *
 * Every rule is checked again with the order locked, and the result must be the
 * same text the customer agreed to. See OM_Orders for access control.
 */
public without sharing class OM_RequestChange {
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
      label='Change Type'
      description='address, quantity or cancel'
      required=true
    )
    public String changeType;
    @InvocableVariable(
      label='Item Number'
      description='Position of the product in the order. Only for a quantity change.'
    )
    public String itemNumber;
    @InvocableVariable(
      label='New Quantity'
      description='New whole quantity. 0 removes the product. Only for a quantity change.'
    )
    public String newQuantity;
    @InvocableVariable(
      label='New Address'
      description='Complete new delivery address. Only for an address change.'
    )
    public String newAddress;
    @InvocableVariable(
      label='Reason'
      description='Why the customer wants the change'
    )
    public String reason;
    @InvocableVariable(
      label='Agreed Proposal'
      description='The exact text the customer agreed to'
      required=true
    )
    public String agreedProposal;
  }

  public class Result {
    @InvocableVariable(
      label='Request Number'
      description='Case number of the new request'
    )
    public String requestNumber;
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when it did not'
    )
    public String errorMessage;
  }

  /**
   * Open a change request for the verified contact. Only after a clear yes.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Request My Order Change'
    description='Open a change request for the verified contact. Only after a clear yes.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      result.isSuccess = false;
      try {
        lockOrder(request);
        OM_ChangeRequest change = new OM_ChangeRequest(toCheck(request));
        if (change.summarize() != request.agreedProposal) {
          throw new OM_ChangeRequest.RequestException(
            'The order has changed since you saw it. Please look at it again.'
          );
        }
        result.requestNumber = change.save();
        result.isSuccess = true;
        result.errorMessage = '';
      } catch (OM_ChangeRequest.RequestException refusal) {
        result.errorMessage = refusal.getMessage();
      } catch (Exception e) {
        // Never surface internal errors to a customer.
        System.debug(LoggingLevel.ERROR, 'OM_RequestChange: ' + e.getMessage());
        result.errorMessage = OM_Orders.TRY_LATER;
      }
      results.add(result);
    }
    return results;
  }

  /** Makes a second request for the same order wait, so it sees this one. */
  private static void lockOrder(Request request) {
    Id contactId = OM_GetOrder.toContactId(request.contactId);
    if (contactId == null || String.isBlank(request.orderNumber)) {
      throw new OM_ChangeRequest.RequestException(OM_Orders.NOT_FOUND);
    }
    List<Order> locked = [
      SELECT Id
      FROM Order
      WHERE
        OrderNumber IN :OM_Orders.numberForms(request.orderNumber)
        AND BillToContactId = :contactId
      WITH SYSTEM_MODE
      FOR UPDATE
    ];
    if (locked.isEmpty()) {
      throw new OM_ChangeRequest.RequestException(OM_Orders.NOT_FOUND);
    }
  }

  private static OM_CheckChange.Request toCheck(Request request) {
    OM_CheckChange.Request check = new OM_CheckChange.Request();
    check.contactId = request.contactId;
    check.orderNumber = request.orderNumber;
    check.changeType = request.changeType;
    check.itemNumber = request.itemNumber;
    check.newQuantity = request.newQuantity;
    check.newAddress = request.newAddress;
    check.reason = request.reason;
    return check;
  }
}
