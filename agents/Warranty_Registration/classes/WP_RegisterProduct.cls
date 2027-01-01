/**
 * Backs Warranty_Registration action register_product: target "apex://WP_RegisterProduct".
 * Saves a confirmed registration as an asset. Checks every rule again, and saves only what the customer agreed to.
 *
 * `without sharing` + SYSTEM_MODE: the agent user has no access to assets. See WP_RegistrationChecker.
 */
public without sharing class WP_RegisterProduct {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Product Id'
      description='Id returned by WP Check Registration, never from the customer'
      required=true
    )
    public String productId;
    @InvocableVariable(
      label='Serial Number'
      description='Serial number the customer agreed to'
      required=true
    )
    public String serialNumber;
    @InvocableVariable(
      label='Purchase Date'
      description='Purchase date the customer agreed to, yyyy-MM-dd'
      required=true
    )
    public String purchaseDate;
    @InvocableVariable(
      label='Confirmed Summary'
      description='The exact text the customer agreed to'
      required=true
    )
    public String confirmedSummary;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What was saved, to repeat to the customer'
    )
    public String message = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, in words for the customer'
    )
    public String errorMessage = '';
  }

  /**
   * Register a product for the verified customer. Only after a clear yes.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='WP Register Product'
    description='Register a product for the verified customer. Only after a clear yes'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<WP_RegistrationChecker.Registration> registrations = new List<WP_RegistrationChecker.Registration>();
    for (Request request : requests) {
      results.add(new Result());
      WP_RegistrationChecker.Registration item = new WP_RegistrationChecker.Registration();
      item.contactId = request.contactId;
      item.serialNumber = request.serialNumber;
      item.productRef = request.productId;
      item.purchaseDate = request.purchaseDate;
      registrations.add(item);
    }
    try {
      save(requests, WP_RegistrationChecker.check(registrations), results);
    } catch (Exception e) {
      // Customers never see internal errors.
      for (Result result : results) {
        result.isSuccess = false;
        result.message = '';
        result.errorMessage = WP_Text.TRY_LATER;
      }
    }
    return results;
  }

  private static void save(
    List<Request> requests,
    List<WP_RegistrationChecker.Proposal> proposals,
    List<Result> results
  ) {
    List<Asset> records = new List<Asset>();
    List<Integer> positions = new List<Integer>();
    Set<String> usedKeys = new Set<String>();
    for (Integer i = 0; i < proposals.size(); i++) {
      WP_RegistrationChecker.Proposal proposal = proposals[i];
      if (proposal.record == null) {
        results[i].errorMessage = proposal.errorMessage;
      } else if (proposal.summary != requests[i].confirmedSummary) {
        results[i]
          .errorMessage = 'Something changed since you agreed. Please check the details again.';
      } else if (!usedKeys.add(proposal.record.WP_Serial_Key__c)) {
        results[i].errorMessage = WP_RegistrationChecker.NEEDS_PERSON;
      } else {
        records.add(proposal.record);
        positions.add(i);
      }
    }
    // The unique serial key stops a second registration that arrives at the same moment.
    List<Database.SaveResult> saved = Database.insert(
      records,
      false,
      AccessLevel.SYSTEM_MODE
    );
    for (Integer i = 0; i < saved.size(); i++) {
      Result result = results[positions[i]];
      result.isSuccess = saved[i].isSuccess();
      if (result.isSuccess) {
        result.message =
          'Registered ' +
          records[i].Name +
          ' with serial number ' +
          records[i].SerialNumber +
          '.';
      } else {
        result.errorMessage = WP_RegistrationChecker.NEEDS_PERSON;
      }
    }
  }
}
