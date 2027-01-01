/**
 * Backs Billing_Help action prepare_dispute: target "apex://BL_PrepareDispute".
 * Read-only. Checks a dispute and returns the exact text the customer is asked
 * to confirm. BL_OpenDispute runs the same check again before it saves.
 */
public without sharing class BL_PrepareDispute {
  private static final Integer MAX_REASON = 1000;
  // 13 to 19 digits, with or without spaces or dashes: likely a card number.
  private static final String CARD = '(?<!\\d)\\d(?:[ -]?\\d){12,18}(?!\\d)';
  private static final String IBAN = '(?i)\\b[A-Z]{2}\\d{2}(?: ?[A-Z0-9]{4}){3,7}(?: ?[A-Z0-9]{1,3})?\\b';

  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified Contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Invoice Number'
      description='Invoice number, or latest'
      required=true
    )
    public String invoiceRef;
    @InvocableVariable(
      label='Charge'
      description='Name of the disputed charge, or all for the whole invoice'
      required=true
    )
    public String charge;
    @InvocableVariable(
      label='Reason'
      description='Why the customer disagrees, in their words'
      required=true
    )
    public String reason;
  }

  public class Result {
    @InvocableVariable(
      label='Summary'
      description='The dispute exactly as it will be saved, for the customer to confirm'
    )
    public String summary;
    @InvocableVariable(
      label='Is Success'
      description='Whether this dispute can be opened'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason why it cannot be opened'
    )
    public String errorMessage;
  }

  /** A dispute that passed every check. */
  public class Dispute {
    public BL_Invoice__c invoice;
    public String summary;
  }

  /**
   * Check a billing dispute for the verified customer and return the text to confirm. Saves nothing.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='BL Prepare Dispute'
    description='Check a billing dispute for the verified customer and return the text to confirm. Saves nothing.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      Result res = new Result();
      try {
        res.summary = check(
            req.contactId,
            req.invoiceRef,
            req.charge,
            req.reason
          )
          .summary;
        res.isSuccess = true;
      } catch (BL_Invoices.BillingException e) {
        res.isSuccess = false;
        res.errorMessage = e.getMessage();
      } catch (Exception e) {
        System.debug(
          LoggingLevel.ERROR,
          'BL_PrepareDispute: ' + e.getMessage()
        );
        res.isSuccess = false;
        res.errorMessage = 'Disputes cannot be prepared right now.';
      }
      out.add(res);
    }
    return out;
  }

  /** Checks a dispute without saving. Throws BillingException with a message for the customer. */
  public static Dispute check(
    String contactId,
    String invoiceRef,
    String charge,
    String reason
  ) {
    List<BL_Invoice__c> invoices = BL_Invoices.load(contactId);
    Integer position = BL_Invoices.find(invoices, invoiceRef);
    if (position < 0) {
      throw new BL_Invoices.BillingException(BL_Invoices.NOT_FOUND);
    }
    BL_Invoice__c inv = invoices[position];
    if (inv.Status__c == 'Void') {
      throw new BL_Invoices.BillingException(
        'Invoice ' +
          inv.Name +
          ' was cancelled, so there is nothing to dispute.'
      );
    }
    Case existing = BL_Invoices.openDisputes(
        contactId,
        new List<BL_Invoice__c>{ inv }
      )
      .get(inv.Id);
    if (existing != null) {
      throw new BL_Invoices.BillingException(
        'Invoice ' +
          inv.Name +
          ' already has an open dispute: case ' +
          existing.CaseNumber +
          '.'
      );
    }
    if (String.isBlank(reason)) {
      throw new BL_Invoices.BillingException(
        'A reason for the dispute is needed.'
      );
    }
    Dispute result = new Dispute();
    result.invoice = inv;
    result.summary =
      'Invoice: ' +
      inv.Name +
      '\nDisputed: ' +
      chargeText(inv, charge) +
      '\nReason: ' +
      hidePaymentDetails(reason.trim()).abbreviate(MAX_REASON);
    return result;
  }

  private static String chargeText(BL_Invoice__c inv, String charge) {
    String iso = BL_Invoices.currencyOf(inv);
    String wanted = charge == null ? '' : charge.trim();
    if (wanted.equalsIgnoreCase('all')) {
      return 'the whole invoice, ' + BL_Invoices.money(inv.Total__c, iso);
    }
    List<String> names = new List<String>();
    List<BL_Invoice_Line__c> exact = new List<BL_Invoice_Line__c>();
    List<BL_Invoice_Line__c> partial = new List<BL_Invoice_Line__c>();
    for (BL_Invoice_Line__c line : inv.Charges__r) {
      names.add(line.Name + ' ' + BL_Invoices.money(line.Amount__c, iso));
      if (line.Name.equalsIgnoreCase(wanted)) {
        exact.add(line);
      } else if (
        wanted != '' &&
        (line.Name.containsIgnoreCase(wanted) ||
        wanted.containsIgnoreCase(line.Name))
      ) {
        partial.add(line);
      }
    }
    List<BL_Invoice_Line__c> matches = exact.isEmpty() ? partial : exact;
    if (matches.size() != 1) {
      throw new BL_Invoices.BillingException(
        'Please say which charge on invoice ' +
          inv.Name +
          ' you mean, or that you mean the whole invoice. Charges: ' +
          String.join(names, '; ') +
          '.'
      );
    }
    return matches[0].Name +
      ', ' +
      BL_Invoices.money(matches[0].Amount__c, iso);
  }

  /** Card and bank numbers must never be stored on a case. */
  @TestVisible
  private static String hidePaymentDetails(String text) {
    return text.replaceAll(IBAN, '[removed]').replaceAll(CARD, '[removed]');
  }
}
