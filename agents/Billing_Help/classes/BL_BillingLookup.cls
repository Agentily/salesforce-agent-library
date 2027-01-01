/**
 * Backs Billing_Help action lookup_billing: target "apex://BL_BillingLookup".
 * Read-only. Returns the balance and recent invoices ("all"), or one invoice
 * explained charge by charge. "Not found" and "not yours" give the same
 * message, so invoice numbers cannot be probed.
 */
public without sharing class BL_BillingLookup {
  private static final Integer LISTED = 12;

  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified Contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='View'
      description='An invoice number, latest, or all for the balance and recent invoices'
      required=true
    )
    public String view;
  }

  public class Result {
    @InvocableVariable(
      label='Billing Data'
      description='Customer-safe billing details'
    )
    public String billingData;
    @InvocableVariable(
      label='Is Success'
      description='Whether billing data was found for this customer'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when nothing is returned'
    )
    public String errorMessage;
  }

  /**
   * Return the verified customer's balance and invoices, or explain one of their invoices.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='BL Look Up Billing'
    description='Return the verified customer\'s balance and invoices, or explain one of their invoices'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      Result res = new Result();
      try {
        res.billingData = lookup(req);
        res.isSuccess = true;
      } catch (BL_Invoices.BillingException e) {
        res.isSuccess = false;
        res.errorMessage = e.getMessage();
      } catch (Exception e) {
        // Never surface internal errors to a customer.
        System.debug(LoggingLevel.ERROR, 'BL_BillingLookup: ' + e.getMessage());
        res.isSuccess = false;
        res.errorMessage = 'Billing details are not available right now.';
      }
      out.add(res);
    }
    return out;
  }

  private static String lookup(Request req) {
    List<BL_Invoice__c> invoices = BL_Invoices.load(req.contactId);
    if (invoices.isEmpty()) {
      throw new BL_Invoices.BillingException(
        'No invoices were found on your account.'
      );
    }
    if (String.isBlank(req.view) || req.view.trim().equalsIgnoreCase('all')) {
      return overview(req.contactId, invoices);
    }
    Integer position = BL_Invoices.find(invoices, req.view);
    if (position < 0) {
      throw new BL_Invoices.BillingException(BL_Invoices.NOT_FOUND);
    }
    return detail(
      req.contactId,
      invoices[position],
      position + 1 < invoices.size() ? invoices[position + 1] : null
    );
  }

  private static String overview(
    String contactId,
    List<BL_Invoice__c> invoices
  ) {
    Map<String, Decimal> due = new Map<String, Decimal>();
    Map<String, Decimal> overdue = new Map<String, Decimal>();
    for (BL_Invoice__c inv : invoices) {
      String iso = BL_Invoices.currencyOf(inv);
      add(due, iso, inv.Balance_Due__c);
      add(overdue, iso, isOverdue(inv) ? inv.Balance_Due__c : 0);
    }
    List<String> lines = new List<String>{
      'Today: ' + BL_Invoices.day(Date.today())
    };
    for (String iso : due.keySet()) {
      lines.add(
        'Total balance to pay: ' +
          BL_Invoices.money(due.get(iso), iso) +
          ' (of which overdue: ' +
          BL_Invoices.money(overdue.get(iso), iso) +
          ')'
      );
    }
    if (invoices.size() == BL_Invoices.MAX_INVOICES) {
      lines.add(
        'Only the newest ' + BL_Invoices.MAX_INVOICES + ' invoices are counted.'
      );
    }
    Map<Id, Case> disputes = BL_Invoices.openDisputes(contactId, invoices);
    lines.add(
      'Invoices, newest first (' +
        Math.min(LISTED, invoices.size()) +
        ' of ' +
        invoices.size() +
        '):'
    );
    for (Integer i = 0; i < Math.min(LISTED, invoices.size()); i++) {
      BL_Invoice__c inv = invoices[i];
      String iso = BL_Invoices.currencyOf(inv);
      List<String> charges = new List<String>();
      for (BL_Invoice_Line__c charge : inv.Charges__r) {
        charges.add(
          charge.Name + ' ' + BL_Invoices.money(charge.Amount__c, iso)
        );
      }
      lines.add('- ' + header(inv, iso) + disputeText(disputes.get(inv.Id)));
      lines.add(
        '  Charges: ' +
        (charges.isEmpty() ? 'none listed' : String.join(charges, '; '))
      );
    }
    return String.join(lines, '\n').abbreviate(12000);
  }

  private static String detail(
    String contactId,
    BL_Invoice__c inv,
    BL_Invoice__c previous
  ) {
    String iso = BL_Invoices.currencyOf(inv);
    Case dispute = BL_Invoices.openDisputes(
        contactId,
        new List<BL_Invoice__c>{ inv }
      )
      .get(inv.Id);
    List<String> lines = new List<String>{
      'Today: ' + BL_Invoices.day(Date.today()),
      header(inv, iso) + disputeText(dispute),
      'Charges:'
    };
    if (inv.Charges__r.isEmpty()) {
      lines.add('- none listed');
    }
    for (BL_Invoice_Line__c charge : inv.Charges__r) {
      lines.add(chargeText(charge, iso));
    }
    if (previous != null && BL_Invoices.currencyOf(previous) == iso) {
      lines.addAll(compare(inv, previous, iso));
    }
    return String.join(lines, '\n').abbreviate(12000);
  }

  private static String header(BL_Invoice__c inv, String iso) {
    String status = inv.Status__c;
    if (isOverdue(inv)) {
      status = 'Overdue';
    } else if (status == 'Void') {
      status = 'Void (cancelled, nothing to pay)';
    }
    return 'Invoice ' +
      inv.Name +
      ', issued ' +
      BL_Invoices.day(inv.Invoice_Date__c) +
      ', due ' +
      BL_Invoices.day(inv.Due_Date__c) +
      ', status: ' +
      status +
      ', total ' +
      BL_Invoices.money(inv.Total__c, iso) +
      ', paid ' +
      BL_Invoices.money(inv.Amount_Paid__c, iso) +
      ', still to pay ' +
      BL_Invoices.money(inv.Balance_Due__c, iso);
  }

  private static String chargeText(BL_Invoice_Line__c charge, String iso) {
    String text =
      '- ' +
      charge.Name +
      ' (' +
      charge.Charge_Type__c +
      '): ' +
      BL_Invoices.money(charge.Amount__c, iso);
    if (charge.Quantity__c != null && charge.Unit_Price__c != null) {
      text +=
        ' = ' +
        charge.Quantity__c.stripTrailingZeros().toPlainString() +
        ' x ' +
        iso +
        ' ' +
        charge.Unit_Price__c.stripTrailingZeros().toPlainString();
    }
    if (charge.Period_Start__c != null && charge.Period_End__c != null) {
      text +=
        ', for ' +
        BL_Invoices.day(charge.Period_Start__c) +
        ' to ' +
        BL_Invoices.day(charge.Period_End__c);
    }
    return text +
      '. Why: ' +
      (String.isBlank(charge.Explanation__c)
        ? 'no explanation on record'
        : charge.Explanation__c);
  }

  /** What changed since the previous invoice, worked out here, not by the model. */
  private static List<String> compare(
    BL_Invoice__c inv,
    BL_Invoice__c previous,
    String iso
  ) {
    Map<String, Decimal> before = totals(previous);
    Map<String, Decimal> now = totals(inv);
    Decimal change = orZero(inv.Total__c) - orZero(previous.Total__c);
    List<String> lines = new List<String>{
      'Compared with the previous invoice, ' +
      previous.Name +
      ' (total ' +
      BL_Invoices.money(previous.Total__c, iso) +
      '): ' +
      (change == 0
        ? 'the same total'
        : BL_Invoices.money(Math.abs(change), iso) +
          (change > 0 ? ' higher' : ' lower'))
    };
    for (String name : now.keySet()) {
      if (!before.containsKey(name)) {
        lines.add(
          '- new: ' + name + ' ' + BL_Invoices.money(now.get(name), iso)
        );
      } else if (before.get(name) != now.get(name)) {
        lines.add(
          '- changed: ' +
            name +
            ' from ' +
            BL_Invoices.money(before.get(name), iso) +
            ' to ' +
            BL_Invoices.money(now.get(name), iso)
        );
      }
    }
    for (String name : before.keySet()) {
      if (!now.containsKey(name)) {
        lines.add(
          '- no longer there: ' +
            name +
            ' ' +
            BL_Invoices.money(before.get(name), iso)
        );
      }
    }
    return lines;
  }

  private static Map<String, Decimal> totals(BL_Invoice__c inv) {
    Map<String, Decimal> byName = new Map<String, Decimal>();
    for (BL_Invoice_Line__c charge : inv.Charges__r) {
      add(byName, charge.Name, charge.Amount__c);
    }
    return byName;
  }

  private static void add(
    Map<String, Decimal> sums,
    String key,
    Decimal amount
  ) {
    sums.put(key, orZero(sums.get(key)) + orZero(amount));
  }

  private static Decimal orZero(Decimal value) {
    return value == null ? 0 : value;
  }

  private static Boolean isOverdue(BL_Invoice__c inv) {
    return inv.Balance_Due__c > 0 && inv.Due_Date__c < Date.today();
  }

  private static String disputeText(Case dispute) {
    return dispute == null
      ? ''
      : ', open dispute: case ' +
        dispute.CaseNumber +
        ' (' +
        dispute.Status +
        ')';
  }
}
