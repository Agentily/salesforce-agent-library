/**
 * Backs Billing_Help action open_dispute: target "apex://BL_OpenDispute".
 * The only write in the agent, apart from the verification fields. Opens a
 * case for the billing team. Never changes an invoice, an amount or a payment.
 */
public without sharing class BL_OpenDispute {
  private static final String FAILED = 'The dispute could not be opened, and nothing was saved.';

  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified Contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Invoice Number'
      description='Invoice number the customer confirmed'
      required=true
    )
    public String invoiceRef;
    @InvocableVariable(
      label='Charge'
      description='Charge the customer confirmed, or all'
      required=true
    )
    public String charge;
    @InvocableVariable(
      label='Reason'
      description='Reason the customer confirmed'
      required=true
    )
    public String reason;
    @InvocableVariable(
      label='Confirmed Summary'
      description='The exact text the customer agreed to, from BL_PrepareDispute'
      required=true
    )
    public String confirmedSummary;
  }

  public class Result {
    @InvocableVariable(
      label='Case Number'
      description='Number of the new dispute case'
    )
    public String caseNumber;
    @InvocableVariable(
      label='Is Success'
      description='Whether the dispute was opened'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when nothing was saved'
    )
    public String errorMessage;
  }

  /**
   * Open a billing dispute case for the verified customer.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='BL Open Dispute'
    description='Open a billing dispute case for the verified customer (write; requires prior customer confirmation)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      Result res = new Result();
      Savepoint sp = Database.setSavepoint();
      try {
        res.caseNumber = open(req);
        res.isSuccess = true;
      } catch (BL_Invoices.BillingException e) {
        Database.rollback(sp);
        res.isSuccess = false;
        res.errorMessage = 'Nothing was saved. ' + e.getMessage();
      } catch (Exception e) {
        Database.rollback(sp);
        System.debug(LoggingLevel.ERROR, 'BL_OpenDispute: ' + e.getMessage());
        res.isSuccess = false;
        res.errorMessage = FAILED;
      }
      out.add(res);
    }
    return out;
  }

  private static String open(Request req) {
    BL_PrepareDispute.Dispute dispute = BL_PrepareDispute.check(
      req.contactId,
      req.invoiceRef,
      req.charge,
      req.reason
    );
    // Save only what the customer saw. The invoice may have changed since.
    if (dispute.summary != req.confirmedSummary) {
      throw new BL_Invoices.BillingException(
        'The invoice has changed since you confirmed. Please check the details again.'
      );
    }
    // Lock the invoice, then look again, so two requests cannot open two cases.
    List<BL_Invoice__c> locked = [
      SELECT Id
      FROM BL_Invoice__c
      WHERE Id = :dispute.invoice.Id AND Contact__c = :req.contactId
      WITH SYSTEM_MODE
      FOR UPDATE
    ];
    if (
      locked.isEmpty() ||
      !BL_Invoices.openDisputes(req.contactId, locked).isEmpty()
    ) {
      throw new BL_Invoices.BillingException(
        'This invoice already has an open dispute.'
      );
    }
    Case record = new Case(
      ContactId = req.contactId,
      BL_Invoice__c = dispute.invoice.Id,
      Subject = 'Billing dispute: ' + dispute.invoice.Name,
      Description = dispute.summary +
        '\n\nOpened by the Billing Help agent after the customer verified their identity and confirmed these details.'
    );
    Database.DMLOptions options = new Database.DMLOptions();
    options.assignmentRuleHeader.useDefaultRule = true;
    Database.insert(record, options, AccessLevel.SYSTEM_MODE);
    return [
      SELECT CaseNumber
      FROM Case
      WHERE Id = :record.Id
      WITH SYSTEM_MODE
    ]
    .CaseNumber;
  }
}
