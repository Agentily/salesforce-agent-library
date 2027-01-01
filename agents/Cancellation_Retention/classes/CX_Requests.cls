/**
 * Shared rules for Cancellation_Retention: which items a customer can cancel,
 * which requests are already open, and which offers may be shown.
 *
 * `without sharing` + SYSTEM_MODE: the agent user has no sharing access to
 * customer records. The ContactId filters below are the access control. Do not
 * remove them, and always bind contactId from the verified session variable.
 */
public without sharing class CX_Requests {
  public static final String CANCEL = 'cancel';
  public static final String OFFER = 'offer';
  public static final String EVERYTHING = 'Everything on the account';
  public static final Set<String> REASONS = new Set<String>{
    'price',
    'usage',
    'features',
    'service',
    'moving',
    'other'
  };
  private static final Map<String, String> SUBJECTS = new Map<String, String>{
    CANCEL => 'Cancellation request: ',
    OFFER => 'Offer accepted: '
  };

  @TestVisible
  private static List<CX_Offer__mdt> testOffers;

  /** The verified contact, or null when the Id is blank, invalid or unknown. */
  public static Id verifiedContact(String contactId) {
    if (String.isBlank(contactId) || !(contactId instanceof Id)) {
      return null;
    }
    List<Contact> found = [
      SELECT Id
      FROM Contact
      WHERE Id = :contactId
      WITH SYSTEM_MODE
      LIMIT 1
    ];
    return found.isEmpty() ? null : found[0].Id;
  }

  /** The contact's own current assets, by the name shown to the customer. */
  public static Map<String, Asset> items(Id contactId) {
    Map<String, Asset> byLabel = new Map<String, Asset>();
    if (contactId == null) {
      return byLabel;
    }
    List<Asset> assets = [
      SELECT Id, Name, SerialNumber
      FROM Asset
      WHERE ContactId = :contactId AND Status != 'Obsolete'
      WITH SYSTEM_MODE
      ORDER BY Name, CreatedDate
      LIMIT 100
    ];
    Map<String, Integer> sameName = new Map<String, Integer>();
    for (Asset a : assets) {
      Integer count = sameName.get(a.Name.toLowerCase());
      sameName.put(a.Name.toLowerCase(), count == null ? 1 : count + 1);
    }
    for (Asset a : assets) {
      String label = a.Name;
      if (sameName.get(a.Name.toLowerCase()) > 1) {
        label += String.isBlank(a.SerialNumber)
          ? ' (item ' + (byLabel.size() + 1) + ')'
          : ' (serial number ' + a.SerialNumber + ')';
      }
      byLabel.put(label, a);
    }
    return byLabel;
  }

  /** Case subject for the customer's choice, cut to the field length. */
  public static String subject(String choice, String itemName) {
    return (SUBJECTS.get(choice) + itemName).left(255);
  }

  /** The number of the contact's open request of this kind, or null. */
  public static String openRequest(
    Id contactId,
    String choice,
    Id assetId,
    String itemName
  ) {
    if (contactId == null || !SUBJECTS.containsKey(choice)) {
      return null;
    }
    String anyItem = SUBJECTS.get(choice) + '%';
    String sameItem = subject(choice, itemName);
    // A request to cancel everything also covers each single item.
    String allItems = subject(choice, EVERYTHING);
    for (Case c : [
      SELECT CaseNumber, Subject, AssetId
      FROM Case
      WHERE
        ContactId = :contactId
        AND IsClosed = FALSE
        AND Subject LIKE :anyItem
      WITH SYSTEM_MODE
      ORDER BY CreatedDate DESC
      LIMIT 200
    ]) {
      Boolean sameAsset = assetId != null && c.AssetId == assetId;
      Boolean sameWords =
        (assetId == null || c.AssetId == null) &&
        sameItem.equalsIgnoreCase(c.Subject);
      if (sameAsset || sameWords || allItems.equalsIgnoreCase(c.Subject)) {
        return c.CaseNumber;
      }
    }
    return null;
  }

  /**
   * The one approved offer that fits, or null. An offer counts as approved only
   * when it is active and its text no longer contains a square bracket.
   */
  public static CX_Offer__mdt offerFor(String reasonCode, String itemName) {
    CX_Offer__mdt best;
    for (CX_Offer__mdt o : allOffers()) {
      if (
        o.Active__c != true ||
        String.isBlank(o.Offer_Text__c) ||
        o.Offer_Text__c.containsAny('[]')
      ) {
        continue;
      }
      Boolean exact = reasonCode.equalsIgnoreCase(o.Reason__c);
      Boolean fitsItem =
        String.isBlank(o.Item_Name_Contains__c) ||
        (itemName != null &&
        itemName.containsIgnoreCase(o.Item_Name_Contains__c));
      if (!fitsItem || !(exact || o.Reason__c == 'any')) {
        continue;
      }
      if (best == null || rank(o, reasonCode) < rank(best, reasonCode)) {
        best = o;
      }
    }
    return best;
  }

  // Offers for the exact reason first, then the lowest order number.
  private static Decimal rank(CX_Offer__mdt o, String reasonCode) {
    Decimal order = o.Order__c == null ? 999 : o.Order__c;
    return reasonCode.equalsIgnoreCase(o.Reason__c) ? order : order + 100000;
  }

  private static List<CX_Offer__mdt> allOffers() {
    if (Test.isRunningTest()) {
      return testOffers == null ? new List<CX_Offer__mdt>() : testOffers;
    }
    return [
      SELECT
        DeveloperName,
        Active__c,
        Reason__c,
        Offer_Text__c,
        Item_Name_Contains__c,
        Order__c
      FROM CX_Offer__mdt
      WITH SYSTEM_MODE
      ORDER BY DeveloperName
    ];
  }

  /** The known reason code at the start of the text, or "other". */
  public static String reason(String reasonCode) {
    if (String.isNotBlank(reasonCode)) {
      for (String code : REASONS) {
        if (reasonCode.trim().startsWithIgnoreCase(code)) {
          return code;
        }
      }
    }
    return 'other';
  }
}
