/**
 * Shows the verified customer's own return requests. Read-only.
 *  - Only cases of this contact that have a return quantity are returned.
 *  - Only PUBLISHED comments are returned, never internal notes.
 *  - "Not found" and "not yours" give the same message.
 * See RT_ReturnRules for why this runs without sharing.
 */
public without sharing class RT_MyReturns {
  private static final Integer MAX_RETURNS = 10;
  private static final String NOTE = 'A person reviews each return. The status does not say whether a refund was approved or paid.';

  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Return Number'
      description='Return number given by the customer, or all'
      required=true
    )
    public String returnNumber;
  }

  public class Result {
    @InvocableVariable(
      label='Returns'
      description='Customer-safe status of the returns'
    )
    public String returns;
    @InvocableVariable(
      label='Is Success'
      description='Whether at least one return was found for this customer'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when nothing is returned'
    )
    public String errorMessage;
  }

  /**
   * Show the status of return requests of the verified contact.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Get My Returns'
    description='Show the status of return requests of the verified contact'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      out.add(getReturns(req));
    }
    return out;
  }

  private static Result getReturns(Request req) {
    Result res = new Result();
    res.isSuccess = false;
    res.errorMessage = RT_ReturnRules.TRY_LATER;
    if (String.isBlank(req.contactId) || String.isBlank(req.returnNumber)) {
      return res;
    }
    try {
      Id verifiedContact = (Id) req.contactId;
      Boolean showAll = req.returnNumber.trim().equalsIgnoreCase('all');
      Set<String> numbers = RT_ReturnRules.numberForms(req.returnNumber);
      List<String> blocks = new List<String>();
      for (Case c : [
        SELECT
          CaseNumber,
          Status,
          IsClosed,
          CreatedDate,
          Return_Quantity__c,
          Return_Order_Product__r.Product2.Name,
          Return_Order_Product__r.Order.OrderNumber,
          (
            SELECT CommentBody, CreatedDate
            FROM CaseComments
            WHERE IsPublished = TRUE
            ORDER BY CreatedDate DESC
            LIMIT 3
          )
        FROM Case
        WHERE ContactId = :verifiedContact AND Return_Quantity__c != NULL
        WITH SYSTEM_MODE
        ORDER BY CreatedDate DESC, CaseNumber DESC
        LIMIT 200
      ]) {
        if (
          blocks.size() < MAX_RETURNS &&
          (showAll || numbers.contains(c.CaseNumber))
        ) {
          blocks.add(describe(c));
        }
      }
      if (blocks.isEmpty()) {
        res.errorMessage = showAll
          ? 'No return requests were found for you.'
          : 'No return request with that number was found for you.';
        return res;
      }
      res.returns = String.join(blocks, '\n') + '\n' + NOTE;
      res.isSuccess = true;
      res.errorMessage = '';
    } catch (Exception e) {
      // Never surface internal errors to a customer.
      System.debug(LoggingLevel.ERROR, 'RT_MyReturns: ' + e.getMessage());
    }
    return res;
  }

  private static String describe(Case c) {
    OrderItem item = c.Return_Order_Product__r;
    String text =
      'Return ' +
      c.CaseNumber +
      ', status: ' +
      c.Status +
      (c.IsClosed ? ' (closed)' : ' (open)') +
      ', requested ' +
      RT_ReturnRules.formatDate(c.CreatedDate.date()) +
      ', quantity ' +
      RT_ReturnRules.formatNumber(c.Return_Quantity__c);
    if (item != null) {
      text +=
        ', product: ' +
        item.Product2.Name +
        ', order ' +
        item.Order.OrderNumber;
    }
    for (CaseComment comment : c.CaseComments) {
      text +=
        '\n  Update ' +
        RT_ReturnRules.formatDate(comment.CreatedDate.date()) +
        ': ' +
        comment.CommentBody.abbreviate(500);
    }
    return text;
  }
}
