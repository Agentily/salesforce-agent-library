/**
 * Reads products and list prices from the price book of a deal. The only source
 * of prices for this agent: a price never comes from the seller or the AI model.
 */
public with sharing class QB_Prices {
  private static final Integer MAX_ENTRIES = 500;

  public Pricebook2 book { get; private set; }
  public String isoCode { get; private set; }

  /**
   * Chooses the price book. Call requireBook() before reading prices.
   * @param deal Opportunity, or null to use the only active price book
   */
  public QB_Prices(Opportunity deal) {
    List<Pricebook2> books = [
      SELECT Name, IsActive
      FROM Pricebook2
      WHERE Id = :deal?.Pricebook2Id OR IsActive = TRUE
      WITH USER_MODE
      ORDER BY Name
      LIMIT 200
    ];
    for (Pricebook2 candidate : books) {
      if (candidate.Id == deal?.Pricebook2Id) {
        book = candidate;
      }
    }
    if (book == null && deal?.Pricebook2Id == null && books.size() == 1) {
      book = books[0];
    }
    isoCode = readCurrency(deal);
  }

  /**
   * Makes sure that there is one active price book to read prices from.
   * @return This object
   * @throws QB_Deals.QuoteException when there is not
   */
  public QB_Prices requireBook() {
    if (book?.IsActive == true) {
      return this;
    }
    throw new QB_Deals.QuoteException(
      (book == null
        ? 'It is not clear which price book to use.'
        : 'This deal uses the price book "' +
          book.Name +
          '", which is not active.') +
      ' Someone has to choose an active price book on the opportunity in Salesforce. This agent can\'t list, choose or change price books.'
    );
  }

  /**
   * Finds active products whose name contains, or whose code is, one of the texts.
   * @param texts What the seller calls the products. An empty list finds everything
   * @return Price book entries, by product name
   */
  public List<PricebookEntry> search(List<String> texts) {
    List<String> patterns = new List<String>();
    for (String text : texts) {
      if (text.replace('%', '').trim() == '') {
        throw new QB_Deals.QuoteException('Say which product you mean.');
      }
      patterns.add('%' + longestWord(text).replace('_', '\\_') + '%');
    }
    Map<String, Object> binds = new Map<String, Object>{
      'bookId' => book.Id,
      'patterns' => patterns,
      'codes' => texts,
      'isoCode' => isoCode
    };
    List<PricebookEntry> found = (List<PricebookEntry>) Database.queryWithBinds(
      'SELECT UnitPrice, Product2Id, Product2.Name, Product2.ProductCode' +
        ' FROM PricebookEntry' +
        ' WHERE Pricebook2Id = :bookId AND IsActive = TRUE AND Product2.IsActive = TRUE' +
        (texts.isEmpty()
          ? ''
          : ' AND (Product2.Name LIKE :patterns OR Product2.ProductCode IN :codes)') +
        (UserInfo.isMultiCurrencyOrganization()
          ? ' AND CurrencyIsoCode = :isoCode'
          : '') +
        ' ORDER BY Product2.Name, Id LIMIT ' +
        MAX_ENTRIES,
      binds,
      AccessLevel.USER_MODE
    );
    return texts.isEmpty() ? found : keepMatching(texts, found);
  }

  /**
   * Picks the one product the seller means.
   * @param text Product name or code
   * @param entries Result of search()
   * @return The price book entry
   * @throws QB_Deals.QuoteException when none, or more than one, matches
   */
  public PricebookEntry pick(String text, List<PricebookEntry> entries) {
    List<PricebookEntry> exact = new List<PricebookEntry>();
    List<PricebookEntry> partial = new List<PricebookEntry>();
    for (PricebookEntry entry : entries) {
      if (isExact(text, entry)) {
        exact.add(entry);
      } else if (hasAllWords(text, entry)) {
        partial.add(entry);
      }
    }
    List<PricebookEntry> matches = exact.isEmpty() ? partial : exact;
    if (matches.isEmpty()) {
      throw new QB_Deals.QuoteException(
        'No active product matching "' +
          text +
          '" was found in the price book ' +
          book.Name +
          '.'
      );
    }
    if (matches.size() > 1) {
      List<String> names = new List<String>();
      for (PricebookEntry entry : matches) {
        if (names.size() < 6) {
          names.add(productLabel(entry));
        }
      }
      throw new QB_Deals.QuoteException(
        'More than one product matches "' +
          text +
          '": ' +
          String.join(names, ', ') +
          '. Ask which one.'
      );
    }
    return matches[0];
  }

  /**
   * Names a product.
   * @param entry Price book entry
   * @return Name, and the code if there is one
   */
  public static String productLabel(PricebookEntry entry) {
    return entry.Product2.Name +
      (String.isBlank(entry.Product2.ProductCode)
        ? ''
        : ' [' + entry.Product2.ProductCode + ']');
  }

  /**
   * Writes an amount.
   * @param amount Amount in the currency of this price book
   * @return For example USD 1,250.00, the same in every locale
   */
  public String money(Decimal amount) {
    List<String> parts = amount.setScale(2, RoundingMode.HALF_UP)
      .toPlainString()
      .split('\\.');
    return isoCode +
      ' ' +
      parts[0].replaceAll('(\\d)(?=(\\d{3})+$)', '$1,') +
      '.' +
      parts[1];
  }

  /**
   * Writes a date.
   * @param day Date to write
   * @return For example 5 Jan 2027, the same in every locale
   */
  public static String formatDate(Date day) {
    return Datetime.newInstance(day, Time.newInstance(12, 0, 0, 0))
      .format('d MMM yyyy');
  }

  /** The query looks for one word only, so check the others here. */
  private static List<PricebookEntry> keepMatching(
    List<String> texts,
    List<PricebookEntry> found
  ) {
    List<PricebookEntry> matching = new List<PricebookEntry>();
    for (PricebookEntry entry : found) {
      for (String text : texts) {
        if (isExact(text, entry) || hasAllWords(text, entry)) {
          matching.add(entry);
          break;
        }
      }
    }
    return matching;
  }

  private static Boolean isExact(String text, PricebookEntry entry) {
    return text.equalsIgnoreCase(entry.Product2.Name) ||
      text.equalsIgnoreCase(entry.Product2.ProductCode);
  }

  /** "Small chairs" should find "Chair Small". */
  private static Boolean hasAllWords(String text, PricebookEntry entry) {
    for (String word : text.replace('%', '').split(' ')) {
      if (!entry.Product2.Name.containsIgnoreCase(stem(word))) {
        return false;
      }
    }
    return true;
  }

  private static String longestWord(String text) {
    String longest = '';
    for (String word : text.replace('%', '').split(' ')) {
      if (stem(word).length() > longest.length()) {
        longest = stem(word);
      }
    }
    return longest;
  }

  /** "Lamps" should find "Lamp". */
  private static String stem(String text) {
    return text.length() > 3 ? text.removeEndIgnoreCase('s') : text;
  }

  private static String readCurrency(Opportunity deal) {
    if (deal == null || !UserInfo.isMultiCurrencyOrganization()) {
      return UserInfo.getDefaultCurrency();
    }
    // CurrencyIsoCode exists only in orgs with several currencies.
    List<SObject> rows = Database.queryWithBinds(
      'SELECT CurrencyIsoCode FROM Opportunity WHERE Id = :dealId',
      new Map<String, Object>{ 'dealId' => deal.Id },
      AccessLevel.USER_MODE
    );
    return (String) rows[0].get('CurrencyIsoCode');
  }
}
