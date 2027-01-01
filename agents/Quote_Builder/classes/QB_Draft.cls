/**
 * One draft quote. Used both to show it and to save it, so products, prices,
 * discounts and totals are worked out the same way each time.
 */
public with sharing class QB_Draft {
  private static final String FROM_DEAL = 'deal products';
  private static final Integer MAX_LINES = 20;
  private static final Integer MAX_DAYS = 365;
  private static final Decimal MAX_QUANTITY = 1000000;
  private static final Pattern LINE_FORMAT = Pattern.compile(
    '(?i)(\\d{1,7}(?:\\.\\d{1,2})?) ?x (.+?)(?: @ ?(\\d{1,3}(?:\\.\\d{1,2})?) ?%)?'
  );

  @TestVisible
  private static QB_Quote_Rule__mdt cachedRule;
  @TestVisible
  private static String ruleName = 'Default';

  private class Line {
    private PricebookEntry entry;
    private Decimal quantity;
    private Decimal price;
    private Decimal discount = 0;
    private String wanted;

    private Decimal total() {
      return (quantity *
        price *
        (100 - discount) /
        100)
        .setScale(2, RoundingMode.HALF_UP);
    }

    private String key() {
      return entry.Id +
        '|' +
        quantity.setScale(2) +
        '|' +
        price.setScale(2, RoundingMode.HALF_UP) +
        '|' +
        discount.setScale(2);
    }
  }

  private Opportunity deal;
  private QB_Prices prices;
  private List<Line> lines = new List<Line>();
  private Date validUntil;

  /**
   * Works out a quote from the price book as it is now.
   * @param dealText Name, account name or Id of an open opportunity
   * @param linesText Products and quantities, or "deal products"
   * @param validDays Days the quote is valid, or blank
   * @throws QB_Deals.QuoteException with a message for the seller when a rule is not met
   */
  public QB_Draft(String dealText, String linesText, String validDays) {
    deal = QB_Deals.find(dealText);
    prices = new QB_Prices(deal).requireBook();
    String text = QB_Deals.tidy(linesText);
    if (text.equalsIgnoreCase(FROM_DEAL)) {
      readDealProducts();
    } else {
      readLines(text);
    }
    checkDiscounts();
    validUntil = Date.today().addDays(readDays(validDays));
  }

  /** @return Id of the opportunity */
  public Id getDealId() {
    return deal.Id;
  }

  /** @return Name and account of the opportunity */
  public String getDealLabel() {
    return QB_Deals.label(deal);
  }

  /**
   * Words the quote for the seller to agree to.
   * @return Exactly what will be saved
   */
  public String summarize() {
    List<String> text = new List<String>{
      'Deal: ' + getDealLabel(),
      'Price book: ' + prices.book.Name
    };
    Decimal total = 0;
    Integer position = 0;
    for (Line item : lines) {
      position++;
      total += item.total();
      text.add(
        position +
          '. ' +
          QB_Prices.productLabel(item.entry) +
          ': ' +
          item.quantity.stripTrailingZeros().toPlainString() +
          ' x ' +
          prices.money(item.price) +
          (item.price == item.entry.UnitPrice
            ? ''
            : ' (price on the deal; list price ' +
              prices.money(item.entry.UnitPrice) +
              ')') +
          // Always said, so that text in a product name can't pass for a discount.
          (item.discount == 0
            ? (item.price < item.entry.UnitPrice
                ? ', no further discount'
                : ', no discount')
            : ', ' +
              item.discount.stripTrailingZeros().toPlainString() +
              '% discount') +
          ' = ' +
          prices.money(item.total())
      );
    }
    text.add('Total, without tax and shipping: ' + prices.money(total));
    text.add('Valid until: ' + QB_Prices.formatDate(validUntil));
    return String.join(text, '\n');
  }

  /**
   * Saves the draft quote. Call it only after a clear yes.
   * @return What was saved, as Salesforce calculated it
   */
  public String save() {
    refuseDuplicate();
    Quote record = new Quote(
      Name = (deal.Name + ' quote').abbreviate(255),
      OpportunityId = deal.Id,
      Pricebook2Id = prices.book.Id,
      Status = 'Draft',
      ExpirationDate = validUntil
    );
    List<QuoteLineItem> items = new List<QuoteLineItem>();
    Savepoint start = Database.setSavepoint();
    try {
      Database.insert(record, AccessLevel.USER_MODE);
      for (Line item : lines) {
        items.add(
          new QuoteLineItem(
            QuoteId = record.Id,
            PricebookEntryId = item.entry.Id,
            Product2Id = item.entry.Product2Id,
            Quantity = item.quantity,
            UnitPrice = item.price,
            Discount = item.discount == 0 ? null : item.discount
          )
        );
      }
      Database.insert(items, AccessLevel.USER_MODE);
    } catch (DmlException e) {
      // Never leave a quote without its products.
      Database.rollback(start);
      throw e;
    }
    Quote saved = [
      SELECT QuoteNumber, Name, TotalPrice
      FROM Quote
      WHERE Id = :record.Id
      WITH USER_MODE
    ];
    return 'Quote number ' +
      saved.QuoteNumber +
      ', "' +
      saved.Name +
      '", status Draft, total ' +
      prices.money(saved.TotalPrice) +
      ' without tax and shipping';
  }

  private void readLines(String text) {
    List<String> names = new List<String>();
    for (String part : text.split(';')) {
      if (String.isNotBlank(part)) {
        Matcher parsed = LINE_FORMAT.matcher(part.trim());
        if (!parsed.matches()) {
          throw new QB_Deals.QuoteException(
            'Each product needs a quantity, such as 2 x Lamp.'
          );
        }
        Line item = new Line();
        item.quantity = Decimal.valueOf(parsed.group(1));
        item.wanted = parsed.group(2).trim();
        if (item.wanted.contains('@')) {
          throw new QB_Deals.QuoteException(
            'Prices come from the price book and can\'t be set here. Only a discount in percent can be added.'
          );
        }
        if (parsed.group(3) != null) {
          item.discount = Decimal.valueOf(parsed.group(3));
        }
        lines.add(item);
        names.add(item.wanted);
      }
    }
    checkSize('Say which products, and how many of each.');
    List<PricebookEntry> entries = prices.search(names);
    for (Line item : lines) {
      item.entry = prices.pick(item.wanted, entries);
      item.price = item.entry.UnitPrice;
    }
  }

  private void readDealProducts() {
    for (OpportunityLineItem product : [
      SELECT
        Quantity,
        UnitPrice,
        TotalPrice,
        PricebookEntryId,
        PricebookEntry.UnitPrice,
        PricebookEntry.Product2Id,
        PricebookEntry.IsActive,
        PricebookEntry.Product2.Name,
        PricebookEntry.Product2.ProductCode
      FROM OpportunityLineItem
      WHERE OpportunityId = :deal.Id
      WITH USER_MODE
      ORDER BY SortOrder, Id
      LIMIT 200
    ]) {
      if (!product.PricebookEntry.IsActive) {
        throw new QB_Deals.QuoteException(
          product.PricebookEntry.Product2.Name +
          ' on this deal is no longer active in the price book.'
        );
      }
      Line item = new Line();
      item.entry = product.PricebookEntry;
      item.quantity = product.Quantity;
      item.price = product.UnitPrice;
      item.discount = discountOf(product);
      lines.add(item);
    }
    checkSize(
      'This deal has no products. Say which products, and how many of each.'
    );
  }

  /**
   * Works out the discount on a deal product. The Discount field itself is hidden
   * from most users by default, so it can't be relied on.
   * @param product Deal product with Quantity, UnitPrice and TotalPrice
   * @return Discount in percent
   */
  public static Decimal discountOf(OpportunityLineItem product) {
    Decimal full = product.Quantity * product.UnitPrice;
    return full == 0
      ? 0
      : ((full - product.TotalPrice) *
          100 /
          full)
          .setScale(2, RoundingMode.HALF_UP);
  }

  private void checkSize(String whenEmpty) {
    if (lines.isEmpty()) {
      throw new QB_Deals.QuoteException(whenEmpty);
    }
    if (lines.size() > MAX_LINES) {
      throw new QB_Deals.QuoteException(
        'One quote can have at most ' + MAX_LINES + ' products here.'
      );
    }
    for (Line item : lines) {
      if (item.quantity <= 0 || item.quantity > MAX_QUANTITY) {
        throw new QB_Deals.QuoteException(
          'Each quantity must be above 0 and at most 1,000,000.'
        );
      }
    }
  }

  private void checkDiscounts() {
    Decimal highest = rule().Max_Discount_Percent__c;
    for (Line item : lines) {
      Decimal listTotal = item.quantity * item.entry.UnitPrice;
      // Counts a lower price on the deal as a discount too.
      Decimal given = listTotal <= 0
        ? item.discount
        : ((listTotal -
            item.quantity * item.price * (100 - item.discount) / 100) *
            100 /
            listTotal)
            .setScale(2, RoundingMode.HALF_UP);
      if (given > highest) {
        throw new QB_Deals.QuoteException(
          'The discount on ' +
            item.entry.Product2.Name +
            ' is ' +
            given.stripTrailingZeros().toPlainString() +
            '%. The most this agent can quote is ' +
            highest.stripTrailingZeros().toPlainString() +
            '%. Ask your manager about more.'
        );
      }
    }
  }

  private static Integer readDays(String raw) {
    String text = QB_Deals.tidy(raw);
    if (text == '') {
      return rule().Default_Valid_Days__c.intValue();
    }
    Integer days = Pattern.matches('\\d{1,3}', text)
      ? Integer.valueOf(text)
      : 0;
    if (days < 1 || days > MAX_DAYS) {
      throw new QB_Deals.QuoteException(
        'A quote can be valid for 1 to ' + MAX_DAYS + ' days.'
      );
    }
    return days;
  }

  private static QB_Quote_Rule__mdt rule() {
    if (cachedRule == null) {
      List<QB_Quote_Rule__mdt> found = [
        SELECT Max_Discount_Percent__c, Default_Valid_Days__c
        FROM QB_Quote_Rule__mdt
        WHERE DeveloperName = :ruleName
        WITH SYSTEM_MODE
        LIMIT 1
      ];
      // No rule means no quote. Never fall back to a guess.
      if (found.isEmpty()) {
        throw new QB_Deals.QuoteException(
          'The Default quote rule is missing. An admin must add it first.'
        );
      }
      cachedRule = found[0];
    }
    return cachedRule;
  }

  /** The same seller can't save the same draft twice on one day. */
  private void refuseDuplicate() {
    List<String> wanted = new List<String>();
    for (Line item : lines) {
      wanted.add(item.key());
    }
    wanted.sort();
    for (Quote other : [
      SELECT
        QuoteNumber,
        (
          SELECT PricebookEntryId, Quantity, UnitPrice, Discount
          FROM QuoteLineItems
        )
      FROM Quote
      WHERE
        OpportunityId = :deal.Id
        AND CreatedById = :UserInfo.getUserId()
        AND CreatedDate = TODAY
        AND ExpirationDate = :validUntil
        AND Status = 'Draft'
      WITH USER_MODE
      ORDER BY CreatedDate DESC
      LIMIT 50
    ]) {
      List<String> existing = new List<String>();
      for (QuoteLineItem item : other.QuoteLineItems) {
        Line same = new Line();
        same.entry = new PricebookEntry(Id = item.PricebookEntryId);
        same.quantity = item.Quantity;
        same.price = item.UnitPrice;
        same.discount = item.Discount ?? 0;
        existing.add(same.key());
      }
      existing.sort();
      if (existing == wanted) {
        throw new QB_Deals.QuoteException(
          'You already saved this draft today: quote number ' +
            other.QuoteNumber +
            '.'
        );
      }
    }
  }
}
