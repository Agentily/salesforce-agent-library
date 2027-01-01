/**
 * Backs Warranty_Registration action check_registration: target "apex://WP_CheckRegistration".
 * Checks a product registration and words it for the customer to agree to. Saves nothing.
 * See WP_RegistrationChecker for the rules and access control.
 */
public with sharing class WP_CheckRegistration {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Serial Number'
      description='Serial number the customer gave'
    )
    public String serialNumber;
    @InvocableVariable(
      label='Product'
      description='Product name or code the customer gave'
    )
    public String product;
    @InvocableVariable(
      label='Purchase Date'
      description='Day the customer bought it, yyyy-MM-dd'
    )
    public String purchaseDate;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Summary'
      description='What would be saved, for the customer to agree to'
    )
    public String summary = '';
    @InvocableVariable(
      label='Product Id'
      description='Internal Id of the catalogue product'
    )
    public String productId = '';
    @InvocableVariable(
      label='Checked Serial'
      description='Serial number as it would be saved'
    )
    public String checkedSerial = '';
    @InvocableVariable(
      label='Checked Date'
      description='Purchase date as it would be saved, yyyy-MM-dd'
    )
    public String checkedDate = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, in words for the customer'
    )
    public String errorMessage = '';
  }

  /**
   * Check a product registration without saving it.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='WP Check Registration'
    description='Check a product registration without saving it'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<WP_RegistrationChecker.Registration> registrations = new List<WP_RegistrationChecker.Registration>();
    for (Request request : requests) {
      results.add(new Result());
      WP_RegistrationChecker.Registration item = new WP_RegistrationChecker.Registration();
      item.contactId = request.contactId;
      item.serialNumber = request.serialNumber;
      item.productRef = request.product;
      item.purchaseDate = request.purchaseDate;
      registrations.add(item);
    }
    try {
      List<WP_RegistrationChecker.Proposal> proposals = WP_RegistrationChecker.check(
        registrations
      );
      for (Integer i = 0; i < results.size(); i++) {
        describe(proposals[i], results[i]);
      }
    } catch (Exception e) {
      // Customers never see internal errors.
      for (Result result : results) {
        result.isSuccess = false;
        result.errorMessage = WP_Text.TRY_LATER;
      }
    }
    return results;
  }

  private static void describe(
    WP_RegistrationChecker.Proposal proposal,
    Result result
  ) {
    result.errorMessage = proposal.errorMessage;
    if (proposal.record == null) {
      return;
    }
    result.summary = proposal.summary;
    result.productId = proposal.record.Product2Id;
    result.checkedSerial = proposal.record.SerialNumber;
    result.checkedDate = String.valueOf(proposal.record.PurchaseDate);
    result.isSuccess = true;
  }
}
