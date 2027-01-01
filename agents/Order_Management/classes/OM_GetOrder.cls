/**
 * Shows the verified customer's own orders and change requests. Read-only.
 * Only PUBLISHED case comments are returned, never internal notes.
 * See OM_Orders for why this runs without sharing.
 */
public without sharing class OM_GetOrder {
  private static final String ALL_ORDERS = 'all';
  private static final Integer MAX_REQUESTS = 5;

  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Order Number'
      description='Order number given by the customer, or all'
      required=true
    )
    public String orderNumber;
  }

  public class Result {
    @InvocableVariable(
      label='Order Details'
      description='Customer-safe text about the orders'
    )
    public String orderDetails;
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when it did not'
    )
    public String errorMessage;
  }

  /**
   * Show one order, or the newest orders, of the verified contact.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Get My Order'
    description='Show one order, or the newest orders, of the verified contact'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      results.add(getOrder(request));
    }
    return results;
  }

  /**
   * Reads the contact Id of the session.
   * @param value Id as text
   * @return The Id, or null when it is not a contact Id
   */
  public static Id toContactId(String value) {
    try {
      Id parsed = Id.valueOf(value);
      return parsed.getSObjectType() == Contact.SObjectType ? parsed : null;
    } catch (Exception e) {
      return null;
    }
  }

  private static Result getOrder(Request request) {
    Result result = new Result();
    result.isSuccess = false;
    result.errorMessage = OM_Orders.TRY_LATER;
    Id contactId = toContactId(request.contactId);
    if (contactId == null || String.isBlank(request.orderNumber)) {
      return result;
    }
    try {
      String text;
      Id orderId;
      if (request.orderNumber.trim().equalsIgnoreCase(ALL_ORDERS)) {
        text = OM_Orders.listRecent(contactId);
        result.errorMessage = 'No orders were found for you.';
      } else {
        Order found = OM_Orders.find(contactId, request.orderNumber);
        text = found == null ? null : OM_Orders.describe(found);
        orderId = found?.Id;
        result.errorMessage = OM_Orders.NOT_FOUND;
      }
      if (text != null) {
        result.orderDetails =
          text +
          '\nChange requests: ' +
          describeRequests(contactId, orderId);
        result.isSuccess = true;
        result.errorMessage = '';
      }
    } catch (Exception e) {
      // Never surface internal errors to a customer.
      System.debug(LoggingLevel.ERROR, 'OM_GetOrder: ' + e.getMessage());
      result.errorMessage = OM_Orders.TRY_LATER;
    }
    return result;
  }

  private static String describeRequests(Id contactId, Id orderId) {
    String text = '';
    Integer shown = 0;
    for (Case request : [
      SELECT
        CaseNumber,
        IsClosed,
        CreatedDate,
        Order_Change_Type__c,
        Order_Change_Order__c,
        Order_Change_Order__r.OrderNumber,
        (
          SELECT CommentBody, CreatedDate
          FROM CaseComments
          WHERE IsPublished = TRUE
          ORDER BY CreatedDate DESC
          LIMIT 2
        )
      FROM Case
      WHERE ContactId = :contactId AND Order_Change_Type__c != NULL
      WITH SYSTEM_MODE
      ORDER BY CreatedDate DESC, CaseNumber DESC
      LIMIT 200
    ]) {
      if (
        shown < MAX_REQUESTS &&
        (orderId == null ||
        request.Order_Change_Order__c == orderId)
      ) {
        text += describeRequest(request);
        shown++;
      }
    }
    return text == ''
      ? 'none'
      : text + '\nA closed request does not show whether the change was made.';
  }

  private static String describeRequest(Case request) {
    String text =
      '\nRequest ' +
      request.CaseNumber +
      ' (' +
      request.Order_Change_Type__c.toLowerCase() +
      ', order ' +
      (request.Order_Change_Order__r?.OrderNumber ?? 'not recorded') +
      '): ' +
      (request.IsClosed ? 'closed' : 'open, waiting for a person') +
      ', sent ' +
      OM_Orders.formatDate(request.CreatedDate.date());
    for (CaseComment comment : request.CaseComments) {
      text +=
        '\n  Update ' +
        OM_Orders.formatDate(comment.CreatedDate.date()) +
        ': ' +
        (comment.CommentBody ?? '').abbreviate(500);
    }
    return text;
  }
}
