/**
 * Loads the verified customer's own products and open warranty claims.
 *
 * `without sharing` + SYSTEM_MODE: the agent user has no access to assets or
 * cases. The contact filter in each query is the access control. Do not remove
 * it, and always pass the contact Id from the verified session.
 */
public without sharing class WP_CustomerProducts {
  /** Most products shown to one customer. */
  public static final Integer MAX_PRODUCTS = 20;

  /**
   * Loads products, newest purchase first. One more than MAX_PRODUCTS is loaded, to tell that there are more.
   * @param contactIds Verified contacts
   * @return The contacts that exist, each with its own products
   */
  public static Map<Id, List<Asset>> load(Set<Id> contactIds) {
    Map<Id, List<Asset>> productsByContact = new Map<Id, List<Asset>>();
    if (contactIds.isEmpty()) {
      return productsByContact;
    }
    Integer rowLimit = MAX_PRODUCTS + 1;
    for (Contact customer : [
      SELECT
        Id,
        (
          SELECT
            Id,
            Name,
            ContactId,
            AccountId,
            SerialNumber,
            PurchaseDate,
            Product2Id,
            Product2.Name,
            Product2.ProductCode,
            Product2.Family
          FROM Assets
          ORDER BY PurchaseDate DESC NULLS LAST, Id
          LIMIT :rowLimit
        )
      FROM Contact
      WHERE Id IN :contactIds
      WITH SYSTEM_MODE
    ]) {
      productsByContact.put(customer.Id, customer.Assets);
    }
    return productsByContact;
  }

  /**
   * Finds open warranty claims.
   * @param assetIds Products to look at
   * @return One open claim for each product that has one
   */
  public static Map<Id, Case> findOpenClaims(Set<Id> assetIds) {
    Map<Id, Case> claimsByAsset = new Map<Id, Case>();
    if (assetIds.isEmpty()) {
      return claimsByAsset;
    }
    for (Case claim : [
      SELECT Id, CaseNumber, AssetId, ContactId
      FROM Case
      WHERE
        AssetId IN :assetIds
        AND IsClosed = FALSE
        AND WP_Warranty_Claim__c = TRUE
      WITH SYSTEM_MODE
      ORDER BY CreatedDate, Id
    ]) {
      claimsByAsset.put(claim.AssetId, claim);
    }
    return claimsByAsset;
  }

  /**
   * Names a product of a customer.
   * @param product The asset
   * @return The catalogue name with its code, or the asset name
   */
  public static String describe(Asset product) {
    return product.Product2 == null
      ? product.Name
      : WP_ProductFinder.describe(product.Product2);
  }

  /**
   * Words the serial number of a product.
   * @param product The asset
   * @return The serial number, or "not on record"
   */
  public static String describeSerial(Asset product) {
    return String.isBlank(product.SerialNumber)
      ? 'not on record'
      : product.SerialNumber;
  }

  /**
   * Words the purchase date of a product.
   * @param product The asset
   * @return The date, or "not on record"
   */
  public static String describePurchase(Asset product) {
    return product.PurchaseDate == null
      ? 'not on record'
      : WP_Text.formatDate(product.PurchaseDate);
  }

  /**
   * Words an open claim. The number is given only to the customer who opened it.
   * @param claim The open claim
   * @param contactId The verified contact
   * @return Text such as open warranty claim 00001026
   */
  public static String describeClaim(Case claim, Id contactId) {
    return claim.ContactId == contactId
      ? 'open warranty claim ' + claim.CaseNumber
      : 'open warranty claim';
  }
}
