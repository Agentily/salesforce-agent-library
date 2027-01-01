/**
 * Finds active products in the catalogue (Product2) from what a customer typed.
 * `without sharing` + SYSTEM_MODE: the agent user has no access to products.
 * Only the name and code of active products ever leave this class.
 */
public without sharing class WP_ProductFinder {
  private static final Integer MAX_SUGGESTIONS = 5;
  private static final Integer MIN_SEARCH_LENGTH = 3;
  private static final Integer MAX_ROWS = 1000;

  /** What was found for one search text. */
  public class Match {
    /** The one product that matches, or null. */
    public Product2 product;
    /** Why there is no single match, in words for the customer. */
    public String errorMessage = '';
  }

  /**
   * Finds one active product for each text. An exact name, code or Id wins.
   * Otherwise a single product whose name contains the text is used.
   * @param searchTexts Names, codes or Ids of products
   * @return One match for each text, in the same order
   */
  public static List<Match> find(List<String> searchTexts) {
    Set<String> exactTexts = new Set<String>();
    Set<String> patterns = new Set<String>();
    Set<Id> productIds = new Set<Id>();
    for (String searchText : searchTexts) {
      String wanted = clean(searchText);
      Id productId = WP_Text.toId(wanted, Product2.SObjectType);
      if (productId != null) {
        productIds.add(productId);
      } else if (wanted != '') {
        exactTexts.add(wanted);
        // The agent repeats products as it was given them: Name (CODE).
        if (wanted.endsWith(')') && wanted.contains(' (')) {
          exactTexts.add(wanted.substringBeforeLast(' ('));
        }
        if (wanted.length() >= MIN_SEARCH_LENGTH) {
          patterns.add('%' + escapeWildcards(wanted) + '%');
        }
      }
    }
    List<Product2> exact = [
      SELECT Id, Name, ProductCode, Family
      FROM Product2
      WHERE
        IsActive = TRUE
        AND (Id IN :productIds
        OR Name IN :exactTexts
        OR ProductCode IN :exactTexts)
      WITH SYSTEM_MODE
      ORDER BY Name, Id
      LIMIT :MAX_ROWS
    ];
    List<Product2> partial = new List<Product2>();
    if (!patterns.isEmpty()) {
      partial = [
        SELECT Id, Name, ProductCode, Family
        FROM Product2
        WHERE IsActive = TRUE AND Name LIKE :patterns
        WITH SYSTEM_MODE
        ORDER BY Name, Id
        LIMIT :MAX_ROWS
      ];
    }
    List<Match> matches = new List<Match>();
    for (String searchText : searchTexts) {
      matches.add(choose(clean(searchText), exact, partial));
    }
    return matches;
  }

  /**
   * Names a product with its code.
   * @param product The product
   * @return Text such as Example Kettle (EK-1)
   */
  public static String describe(Product2 product) {
    return String.isBlank(product.ProductCode)
      ? product.Name
      : product.Name + ' (' + product.ProductCode + ')';
  }

  private static Match choose(
    String wanted,
    List<Product2> exact,
    List<Product2> partial
  ) {
    List<Product2> found = new List<Product2>();
    for (Product2 product : exact) {
      if (
        product.Id == WP_Text.toId(wanted, Product2.SObjectType) ||
        wanted.equalsIgnoreCase(product.Name) ||
        wanted.equalsIgnoreCase(describe(product)) ||
        wanted.equalsIgnoreCase(product.ProductCode)
      ) {
        found.add(product);
      }
    }
    if (found.isEmpty() && wanted.length() >= MIN_SEARCH_LENGTH) {
      for (Product2 product : partial) {
        if (product.Name.containsIgnoreCase(wanted)) {
          found.add(product);
        }
      }
    }
    Match result = new Match();
    if (found.size() == 1) {
      result.product = found[0];
    } else if (found.isEmpty()) {
      result.errorMessage = 'No product with that name or code was found in our catalogue. Check the name or code on the product or the receipt.';
    } else {
      result.errorMessage = 'Several products match. Which one is it: ';
      List<String> names = new List<String>();
      for (Product2 product : found) {
        if (names.size() < MAX_SUGGESTIONS) {
          names.add(describe(product));
        }
      }
      result.errorMessage += String.join(names, '; ');
      result.errorMessage += found.size() > MAX_SUGGESTIONS
        ? '; or another one? There are more, so the full name or the product code helps.'
        : '?';
    }
    return result;
  }

  private static String clean(String raw) {
    return raw == null ? '' : raw.normalizeSpace();
  }

  private static String escapeWildcards(String raw) {
    return raw.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_');
  }
}
