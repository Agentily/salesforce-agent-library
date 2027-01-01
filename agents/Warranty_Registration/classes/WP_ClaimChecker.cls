/**
 * The claim rules, in one place. Used when a claim is proposed and again when it
 * is saved. It only ever looks at the verified customer's own products.
 */
public with sharing class WP_ClaimChecker {
  public static final String NOT_FOUND = 'No such product was found among your registered products.';
  private static final Integer MAX_PROBLEM_LENGTH = 2000;

  /** One claim to check. */
  public class Claim {
    /** Verified contact Id from the session. */
    public String contactId;
    /** Number in the product list, serial number, or asset Id. */
    public String productRef;
    /** What is wrong, in the customer's words. */
    public String problem;
  }

  /** The result of one check. */
  public class Proposal {
    /** The case to save, or null if it can't be saved. */
    public Case record;
    /** What would be saved, for the customer to agree to. */
    public String summary = '';
    /** Why it can't be saved, in words for the customer. Empty if it can. */
    public String errorMessage = '';
  }

  /**
   * Checks claims without saving anything.
   * @param claims What the customers want to claim
   * @return One proposal for each claim, in the same order
   */
  public static List<Proposal> check(List<Claim> claims) {
    Set<Id> contactIds = new Set<Id>();
    for (Claim item : claims) {
      contactIds.add(WP_Text.toId(item.contactId, Contact.SObjectType));
    }
    contactIds.remove(null);
    Map<Id, List<Asset>> productsByContact = WP_CustomerProducts.load(
      contactIds
    );
    List<Asset> chosen = new List<Asset>();
    Set<Id> assetIds = new Set<Id>();
    for (Claim item : claims) {
      Asset product = choose(
        item.productRef,
        productsByContact.get(WP_Text.toId(item.contactId, Contact.SObjectType))
      );
      chosen.add(product);
      assetIds.add(product?.Id);
    }
    assetIds.remove(null);
    Map<Id, Case> openClaims = WP_CustomerProducts.findOpenClaims(assetIds);
    List<Proposal> proposals = new List<Proposal>();
    for (Integer i = 0; i < claims.size(); i++) {
      proposals.add(
        checkOne(claims[i], chosen[i], openClaims.get(chosen[i]?.Id))
      );
    }
    return proposals;
  }

  private static Proposal checkOne(Claim item, Asset product, Case openClaim) {
    Proposal result = new Proposal();
    if (product == null) {
      result.errorMessage = NOT_FOUND;
      return result;
    }
    String name = WP_CustomerProducts.describe(product);
    if (openClaim != null) {
      result.errorMessage =
        'There is already an ' +
        WP_CustomerProducts.describeClaim(openClaim, product.ContactId) +
        ' for ' +
        name +
        '.';
      return result;
    }
    WP_WarrantyTerms.Cover cover = WP_WarrantyTerms.getCover(
      product.Product2,
      product.PurchaseDate
    );
    if (!cover.isCovered) {
      result.errorMessage =
        name +
        ': ' +
        cover.summary +
        '. A claim can\'t be opened here, but a person can look at it and decide.';
      return result;
    }
    if (String.isBlank(item.problem)) {
      result.errorMessage = 'Still needed: what is wrong with the product.';
      return result;
    }
    String problem = item.problem.trim();
    if (problem.length() > MAX_PROBLEM_LENGTH) {
      result.errorMessage = 'The description of the problem is too long. Keep it under 2,000 characters.';
      return result;
    }
    result.summary =
      'Product: ' +
      name +
      '\nSerial number: ' +
      WP_CustomerProducts.describeSerial(product) +
      '\nPurchase date: ' +
      WP_CustomerProducts.describePurchase(product) +
      '\nWarranty: ' +
      cover.summary +
      '\nProblem: ' +
      problem;
    result.record = new Case(
      ContactId = product.ContactId,
      AccountId = product.AccountId,
      AssetId = product.Id,
      WP_Warranty_Claim__c = true,
      Subject = ('Warranty claim: ' + name).abbreviate(255),
      Description = result.summary +
        '\n\nOpened through the AI agent after the customer agreed. No repair, replacement or refund has been promised. The purchase date may be as the customer gave it, without proof of purchase.'
    );
    return result;
  }

  private static Asset choose(String productRef, List<Asset> products) {
    String wanted = productRef == null
      ? ''
      : productRef.deleteWhitespace().removeStart('#');
    if (wanted == '' || products == null) {
      return null;
    }
    for (Integer i = 0; i < products.size(); i++) {
      Boolean isPosition =
        i < WP_CustomerProducts.MAX_PRODUCTS &&
        wanted == String.valueOf(i + 1);
      if (
        isPosition ||
        wanted.equalsIgnoreCase(products[i].SerialNumber?.deleteWhitespace()) ||
        products[i].Id == WP_Text.toId(wanted, Asset.SObjectType)
      ) {
        return products[i];
      }
    }
    return null;
  }
}
