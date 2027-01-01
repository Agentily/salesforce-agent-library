/**
 * Works out warranty cover from the Warranty Term custom metadata records.
 * The only place where cover and end dates are calculated.
 * Reads no customer data. Without a clear term, cover is "not confirmed", never a guess.
 */
public with sharing class WP_WarrantyTerms {
  @TestVisible
  private static List<WP_Warranty_Term__mdt> terms;

  /** Whether one product is covered, and until when. */
  public class Cover {
    /** True only if exactly one valid term applies and the purchase date is usable. */
    public Boolean isConfirmed = false;
    /** True if the product is covered today. */
    public Boolean isCovered = false;
    /** Last covered day. */
    public Date endDate;
    /** The term that applies. */
    public WP_Warranty_Term__mdt term;
    /** The result in words. */
    public String summary = '';
  }

  /**
   * Calculates the cover of one product today.
   * @param product The product with its code and family, or null
   * @param purchaseDate The purchase date on record, or null
   * @return The cover. It is not confirmed if anything needed is missing
   */
  public static Cover getCover(Product2 product, Date purchaseDate) {
    Cover cover = new Cover();
    if (purchaseDate == null || purchaseDate > Date.today()) {
      cover.summary = 'cover can\'t be confirmed, because there is no usable purchase date on record';
      return cover;
    }
    cover.term = findTerm(product, purchaseDate);
    if (cover.term == null) {
      cover.summary = 'cover can\'t be confirmed, because no clear warranty terms are set up for this product';
      return cover;
    }
    cover.isConfirmed = true;
    cover.endDate = purchaseDate.addMonths(cover.term.Months__c.intValue());
    cover.isCovered = cover.endDate >= Date.today();
    cover.summary = cover.isCovered
      ? 'covered until ' + WP_Text.formatDate(cover.endDate)
      : 'not covered, the warranty ended on ' +
        WP_Text.formatDate(cover.endDate);
    return cover;
  }

  // A term for the product code wins over one for the family.
  private static WP_Warranty_Term__mdt findTerm(
    Product2 product,
    Date purchaseDate
  ) {
    if (product == null) {
      return null;
    }
    List<WP_Warranty_Term__mdt> byCode = new List<WP_Warranty_Term__mdt>();
    List<WP_Warranty_Term__mdt> byFamily = new List<WP_Warranty_Term__mdt>();
    for (WP_Warranty_Term__mdt term : loadTerms()) {
      if (
        purchaseDate < (term.Purchased_From__c ?? purchaseDate) ||
        purchaseDate > (term.Purchased_To__c ?? purchaseDate)
      ) {
        continue;
      }
      if (String.isNotBlank(term.Product_Code__c)) {
        if (isSame(term.Product_Code__c, product.ProductCode)) {
          byCode.add(term);
        }
      } else if (isSame(term.Product_Family__c, product.Family)) {
        byFamily.add(term);
      }
    }
    List<WP_Warranty_Term__mdt> matches = byCode.isEmpty() ? byFamily : byCode;
    // Two terms for the same product and date contradict each other, so neither counts.
    return matches.size() == 1 &&
      (matches[0].Months__c ?? 0) > 0
      ? matches[0]
      : null;
  }

  private static Boolean isSame(String termValue, String productValue) {
    return String.isNotBlank(termValue) &&
      String.isNotBlank(productValue) &&
      termValue.trim().equalsIgnoreCase(productValue.trim());
  }

  private static List<WP_Warranty_Term__mdt> loadTerms() {
    if (terms == null) {
      // A query, because getAll() cuts long text to 255 characters.
      terms = [
        SELECT
          DeveloperName,
          Product_Code__c,
          Product_Family__c,
          Months__c,
          Purchased_From__c,
          Purchased_To__c,
          Included__c,
          Not_Included__c
        FROM WP_Warranty_Term__mdt
        WITH SYSTEM_MODE
      ];
    }
    return terms;
  }
}
