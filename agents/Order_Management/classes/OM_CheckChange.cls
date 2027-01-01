/**
 * Checks one change the customer asks for and words it for them to agree to.
 * Read-only. See OM_ChangeRequest for the rules.
 */
public without sharing class OM_CheckChange {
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
  }

  public class Result {
    @InvocableVariable(
      label='Proposal'
      description='The request, worded for the customer to agree to'
    )
    public String proposal;
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when it did not'
    )
    public String errorMessage;
  }

  /**
   * Check a change request of the verified contact. Saves nothing.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Check My Order Change'
    description='Check a change request of the verified contact. Saves nothing.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      result.isSuccess = false;
      try {
        result.proposal = new OM_ChangeRequest(request).summarize();
        result.isSuccess = true;
        result.errorMessage = '';
      } catch (OM_ChangeRequest.RequestException refusal) {
        result.errorMessage = refusal.getMessage();
      } catch (Exception e) {
        // Never surface internal errors to a customer.
        System.debug(LoggingLevel.ERROR, 'OM_CheckChange: ' + e.getMessage());
        result.errorMessage = OM_Orders.TRY_LATER;
      }
      results.add(result);
    }
    return results;
  }
}
