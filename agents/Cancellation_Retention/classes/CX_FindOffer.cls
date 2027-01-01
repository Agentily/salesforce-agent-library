/**
 * Backs Cancellation_Retention action find_offer — target: "apex://CX_FindOffer".
 * Returns at most one approved offer for the customer's reason. The offers are
 * CX_Offer__mdt records, so the model never writes or chooses one. Read-only.
 */
public with sharing class CX_FindOffer {
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified Contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(label='Item Id' description='Checked Asset Id, or blank')
    public String itemId;
    @InvocableVariable(label='Item Name' description='Checked item name')
    public String itemName;
    @InvocableVariable(
      label='Reason Code'
      description='price, usage, features, service, moving or other'
    )
    public String reasonCode;
    @InvocableVariable(
      label='Reason Text'
      description='The reason in the customer\'s own words'
    )
    public String reasonText;
    @InvocableVariable(
      label='Already Offered'
      description='True if this customer has already seen an offer in this conversation'
    )
    public Boolean alreadyOffered;
  }

  public class Result {
    @InvocableVariable(label='Checked Reason' description='Reason code to log')
    public String checkedReason;
    @InvocableVariable(label='Checked Text' description='Reason text to log')
    public String checkedText;
    @InvocableVariable(
      label='Has Offer'
      description='Whether an approved offer fits'
    )
    public Boolean hasOffer;
    @InvocableVariable(
      label='Offer Text'
      description='Approved wording of the offer'
    )
    public String offerText;
  }

  /**
   * Find the one approved offer that fits a cancellation reason.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='CX Find Offer'
    description='Find the one approved offer that fits a cancellation reason (read-only)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      Result res = new Result();
      res.checkedReason = CX_Requests.reason(req.reasonCode);
      res.checkedText = String.isBlank(req.reasonText)
        ? ''
        : req.reasonText.normalizeSpace().left(500);
      res.offerText = '';
      res.hasOffer = false;
      CX_Offer__mdt offer = find(req, res.checkedReason);
      if (offer != null) {
        res.hasOffer = true;
        res.offerText = offer.Offer_Text__c;
      }
      out.add(res);
    }
    return out;
  }

  private static CX_Offer__mdt find(Request req, String reasonCode) {
    Id contactId = CX_Requests.verifiedContact(req.contactId);
    if (contactId == null || req.alreadyOffered == true) {
      return null;
    }
    // Someone who already accepted an offer for this item is not offered again.
    String accepted = CX_Requests.openRequest(
      contactId,
      CX_Requests.OFFER,
      req.itemId instanceof Id ? (Id) req.itemId : null,
      req.itemName
    );
    return accepted == null
      ? CX_Requests.offerFor(reasonCode, req.itemName)
      : null;
  }
}
