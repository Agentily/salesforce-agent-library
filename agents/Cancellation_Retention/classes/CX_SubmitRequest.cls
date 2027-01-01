/**
 * Backs Cancellation_Retention action submit_request — target:
 * "apex://CX_SubmitRequest". The only write in the agent: logs the customer's
 * confirmed choice as a Case. It does not cancel anything or change a price;
 * a person, or your own system, does that.
 *
 * Everything is checked again here: the item must belong to the verified
 * contact, the offer must still be approved, and an open request is not logged
 * twice. See CX_Requests for the access rules.
 */
public without sharing class CX_SubmitRequest {
  private static final String FAILED = 'The request could not be logged. Nothing has changed.';

  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified Contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Choice'
      description='cancel or offer'
      required=true
    )
    public String choice;
    @InvocableVariable(label='Item Id' description='Checked Asset Id, or blank')
    public String itemId;
    @InvocableVariable(
      label='Item Name'
      description='Checked item name, as shown to the customer'
    )
    public String itemName;
    @InvocableVariable(
      label='Reason Code'
      description='Checked reason code, or blank if no reason was given'
    )
    public String reasonCode;
    @InvocableVariable(
      label='Reason Text'
      description='The reason in the customer\'s own words'
    )
    public String reasonText;
    @InvocableVariable(
      label='Offer Text'
      description='Offer the customer was shown, if any'
    )
    public String offerText;
  }

  public class Result {
    @InvocableVariable(
      label='Message'
      description='Customer-safe result, to be passed on as it is'
    )
    public String message;
    @InvocableVariable(
      label='Is Success'
      description='Whether the request is logged'
    )
    public Boolean isSuccess;
  }

  /**
   * Log a confirmed cancellation or accepted offer as a Case.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='CX Submit Request'
    description='Log a confirmed cancellation or accepted offer as a Case (write; requires prior customer confirmation)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      Result res = new Result();
      try {
        submit(req, res);
      } catch (Exception e) {
        // Never surface internal errors to a customer.
        System.debug(LoggingLevel.ERROR, 'CX_SubmitRequest: ' + e.getMessage());
        res.isSuccess = false;
        res.message = FAILED;
      }
      out.add(res);
    }
    return out;
  }

  private static void submit(Request req, Result res) {
    res.isSuccess = false;
    res.message = FAILED;
    Id contactId = CX_Requests.verifiedContact(req.contactId);
    Boolean isCancel = req.choice == CX_Requests.CANCEL;
    if (
      contactId == null ||
      String.isBlank(req.itemName) ||
      (!isCancel && req.choice != CX_Requests.OFFER)
    ) {
      return;
    }
    // Two requests at the same moment wait for each other here.
    List<Contact> locked = [
      SELECT Id
      FROM Contact
      WHERE Id = :contactId
      WITH SYSTEM_MODE
      FOR UPDATE
    ];
    String itemName = req.itemName;
    Id assetId;
    if (String.isNotBlank(req.itemId)) {
      Map<String, Asset> items = CX_Requests.items(locked[0].Id);
      for (String label : items.keySet()) {
        if (items.get(label).Id == req.itemId) {
          assetId = items.get(label).Id;
          itemName = label;
        }
      }
      if (assetId == null) {
        return;
      }
    }
    String open = CX_Requests.openRequest(
      contactId,
      req.choice,
      assetId,
      itemName
    );
    if (open != null) {
      res.isSuccess = true;
      res.message =
        'This was already logged earlier, with reference ' +
        open +
        '. Nothing new was added.';
      return;
    }
    if (!isCancel && !isApproved(req, itemName)) {
      res.message = 'That offer is no longer available, so nothing was logged and nothing has changed.';
      return;
    }
    Case c = new Case(
      ContactId = contactId,
      AssetId = assetId,
      Subject = CX_Requests.subject(req.choice, itemName),
      Description = describe(req, itemName, contactId, assetId)
    );
    Database.insert(c, AccessLevel.SYSTEM_MODE);
    String num = [
      SELECT CaseNumber
      FROM Case
      WHERE Id = :c.Id
      WITH SYSTEM_MODE
    ]
    .CaseNumber;
    res.isSuccess = true;
    res.message = isCancel
      ? 'The cancellation request for ' +
        itemName +
        ' is logged, with reference ' +
        num +
        '. The team still has to complete the cancellation, so it is not cancelled yet.'
      : 'The choice to keep ' +
        itemName +
        ' and take the offer is logged, with reference ' +
        num +
        '. The team still has to apply the offer.';
  }

  private static Boolean isApproved(Request req, String itemName) {
    CX_Offer__mdt offer = CX_Requests.offerFor(
      CX_Requests.reason(req.reasonCode),
      itemName
    );
    return offer != null && offer.Offer_Text__c == req.offerText;
  }

  private static String describe(
    Request req,
    String itemName,
    Id contactId,
    Id assetId
  ) {
    Boolean isCancel = req.choice == CX_Requests.CANCEL;
    List<String> lines = new List<String>{
      isCancel
        ? 'The verified customer confirmed that they want to cancel.'
        : 'The verified customer confirmed that they want to stay and take an offer.',
      'Item: ' +
      itemName +
      (assetId == null ? ' (not linked to an asset)' : ''),
      'Reason: ' +
      (String.isBlank(req.reasonCode)
        ? 'not given'
        : CX_Requests.reason(req.reasonCode))
    };
    if (String.isNotBlank(req.reasonText)) {
      lines.add('In the customer\'s words: ' + req.reasonText.left(500));
    }
    if (String.isNotBlank(req.offerText)) {
      lines.add(
        (isCancel ? 'Offer declined: ' : 'Offer accepted: ') + req.offerText
      );
    }
    if (isCancel) {
      String accepted = CX_Requests.openRequest(
        contactId,
        CX_Requests.OFFER,
        assetId,
        itemName
      );
      if (accepted != null) {
        lines.add('This replaces the open offer request ' + accepted + '.');
      }
    }
    lines.add('Logged by the AI agent. Nothing has been cancelled or changed.');
    return String.join(lines, '\n');
  }
}
