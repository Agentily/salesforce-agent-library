/**
 * Backs Warranty_Registration action get_my_products: target "apex://WP_GetMyProducts".
 * Lists the verified customer's own products with their warranty cover. Saves nothing.
 * See WP_CustomerProducts for access control and WP_WarrantyTerms for the dates.
 */
public with sharing class WP_GetMyProducts {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Products'
      description='Numbered products with cover, and the warranty terms that apply'
    )
    public String products = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, in words for the customer'
    )
    public String errorMessage = '';
  }

  /**
   * List the products of the verified customer and their warranty cover.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='WP Get My Products'
    description='List the products of the verified customer and their warranty cover'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    Set<Id> contactIds = new Set<Id>();
    for (Request request : requests) {
      results.add(new Result());
      contactIds.add(WP_Text.toId(request.contactId, Contact.SObjectType));
    }
    contactIds.remove(null);
    try {
      Map<Id, List<Asset>> productsByContact = WP_CustomerProducts.load(
        contactIds
      );
      Set<Id> assetIds = new Set<Id>();
      for (List<Asset> products : productsByContact.values()) {
        assetIds.addAll(new Map<Id, Asset>(products).keySet());
      }
      Map<Id, Case> openClaims = WP_CustomerProducts.findOpenClaims(assetIds);
      for (Integer i = 0; i < requests.size(); i++) {
        describe(
          productsByContact.get(
            WP_Text.toId(requests[i].contactId, Contact.SObjectType)
          ),
          openClaims,
          results[i]
        );
      }
    } catch (Exception e) {
      // Customers never see internal errors.
      for (Result result : results) {
        result.isSuccess = false;
        result.products = '';
        result.errorMessage = WP_Text.TRY_LATER;
      }
    }
    return results;
  }

  private static void describe(
    List<Asset> products,
    Map<Id, Case> openClaims,
    Result result
  ) {
    if (products == null) {
      result.errorMessage = WP_Text.NO_CUSTOMER;
      return;
    }
    if (products.isEmpty()) {
      result.errorMessage = 'You have no registered products yet.';
      return;
    }
    List<String> lines = new List<String>();
    // Each term is explained once, however many products it applies to.
    Map<String, String> termLetters = new Map<String, String>();
    List<String> termLines = new List<String>();
    Integer shown = Math.min(products.size(), WP_CustomerProducts.MAX_PRODUCTS);
    for (Integer i = 0; i < shown; i++) {
      Asset product = products[i];
      WP_WarrantyTerms.Cover cover = WP_WarrantyTerms.getCover(
        product.Product2,
        product.PurchaseDate
      );
      String line =
        (i + 1) +
        '. ' +
        WP_CustomerProducts.describe(product) +
        ', serial number ' +
        WP_CustomerProducts.describeSerial(product) +
        ', purchase date ' +
        WP_CustomerProducts.describePurchase(product) +
        ': ' +
        cover.summary;
      if (cover.isConfirmed) {
        String termKey = cover.term.DeveloperName;
        if (!termLetters.containsKey(termKey)) {
          String letter = String.fromCharArray(
            new List<Integer>{ 65 + termLetters.size() }
          );
          termLetters.put(termKey, letter);
          termLines.add(describeTerm(letter, cover.term));
        }
        line += ', terms ' + termLetters.get(termKey);
      }
      Case openClaim = openClaims.get(product.Id);
      if (openClaim != null) {
        line +=
          ', has an ' +
          WP_CustomerProducts.describeClaim(openClaim, product.ContactId);
      }
      lines.add(line + '.');
    }
    if (products.size() > shown) {
      lines.add('There are more products. Only the newest are listed here.');
    }
    lines.addAll(termLines);
    result.products = String.join(lines, '\n');
    result.isSuccess = true;
  }

  private static String describeTerm(
    String letter,
    WP_Warranty_Term__mdt term
  ) {
    return 'Terms ' +
      letter +
      '. Included: ' +
      (String.isBlank(term.Included__c) ? 'not recorded' : term.Included__c) +
      ' Not included: ' +
      (String.isBlank(term.Not_Included__c)
        ? 'not recorded'
        : term.Not_Included__c);
  }
}
