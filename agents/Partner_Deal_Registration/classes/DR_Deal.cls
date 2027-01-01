/**
 * A deal as a partner described it, checked and tidied. Used in the same way
 * before the partner confirms and again when the deal is saved.
 */
public with sharing class DR_Deal {
  private static final Integer MAX_NAME = 120;
  private static final Integer MAX_PRODUCT = 255;
  private static final Integer MAX_DESCRIPTION = 1000;
  private static final Integer MAX_YEARS_AHEAD = 3;
  private static final Decimal MAX_VALUE = 1000000000000L;
  private static final String LEGAL_FORMS = ' (incorporated|inc|limited|ltd|llc|llp|plc|corporation|corp|company|co|gmbh|ag|kg|sa|sas|sarl|srl|spa|sl|bv|nv|ab|as|oy|pty|pvt|private|pte)$';

  public String customerName { get; private set; }
  public String customerKey { get; private set; }
  public String customerDomain { get; private set; }
  public String productInterest { get; private set; }
  public Decimal estimatedValue { get; private set; }
  public String currencyCode { get; private set; }
  public Date expectedCloseDate { get; private set; }
  public String description { get; private set; }

  /** A deal in the words of the partner. */
  public class Draft {
    public String customerName;
    public String customerDomain;
    public String productInterest;
    public String estimatedValue;
    public String currencyCode;
    public String expectedCloseDate;
    public String description;
  }

  /**
   * Checks a deal. Refuses it with a reason that is safe to show.
   * @param draft What the partner gave
   */
  public DR_Deal(Draft draft) {
    refuseIfIncomplete(draft);
    customerName = checkLength(
      draft.customerName,
      MAX_NAME,
      'The customer name'
    );
    customerKey = toKey(customerName);
    if (customerKey == '') {
      throw new DR_Rules.RefusalException(
        'The customer name needs letters or numbers.'
      );
    }
    customerDomain = DR_Domains.toCustomerDomain(draft.customerDomain);
    productInterest = checkLength(
      draft.productInterest,
      MAX_PRODUCT,
      'The product interest'
    );
    estimatedValue = toAmount(draft.estimatedValue);
    currencyCode = toCurrency(draft.currencyCode);
    expectedCloseDate = toCloseDate(draft.expectedCloseDate);
    description = checkLength(
      draft.description,
      MAX_DESCRIPTION,
      'The description'
    );
  }

  /**
   * Writes the deal as it will be saved.
   * @return One line for each detail
   */
  public String summarize() {
    return String.join(
      new List<String>{
        'Customer: ' + customerName,
        'Web domain: ' +
        (customerDomain == null
          ? 'none given'
          : DR_Domains.toReadable(customerDomain)),
        'Product interest: ' + productInterest,
        'Estimated value: ' +
        DR_Rules.formatMoney(estimatedValue, currencyCode),
        'Expected close date: ' + DR_Rules.formatDate(expectedCloseDate),
        'Description: ' + description
      },
      '\n'
    );
  }

  /**
   * Builds the record to save. Its status is the default, Submitted.
   * @param partner Partner that registers the deal
   * @return An unsaved registration
   */
  public DR_Deal_Registration__c toRecord(DR_Partners.Partner partner) {
    return new DR_Deal_Registration__c(
      Partner_Account__c = partner.accountId,
      Partner_Contact__c = partner.contactId,
      Customer_Name__c = customerName,
      Customer_Key__c = customerKey,
      Customer_Domain__c = customerDomain,
      Product_Interest__c = productInterest,
      Estimated_Value__c = estimatedValue,
      Currency_Code__c = currencyCode,
      Expected_Close_Date__c = expectedCloseDate,
      Deal_Description__c = description
    );
  }

  /**
   * Makes company names comparable.
   * @param companyName For example "Example Trading, Ltd."
   * @return For example "example trading"
   */
  public static String toKey(String companyName) {
    String key = (companyName ?? '')
      .toLowerCase()
      .replaceAll('[^\\p{L}\\p{M}\\p{N}]+', ' ')
      .trim();
    String shorter = key.replaceFirst(LEGAL_FORMS, '');
    while (shorter != key) {
      key = shorter;
      shorter = key.replaceFirst(LEGAL_FORMS, '');
    }
    return key;
  }

  private static void refuseIfIncomplete(Draft draft) {
    Map<String, String> needed = new Map<String, String>{
      'customer name' => DR_Rules.tidy(draft.customerName),
      // "none" is an answer here.
      'customer web domain' => (draft.customerDomain ?? '').trim(),
      'product interest' => DR_Rules.tidy(draft.productInterest),
      'estimated value' => DR_Rules.tidy(draft.estimatedValue),
      'currency' => DR_Rules.tidy(draft.currencyCode),
      'expected close date' => DR_Rules.tidy(draft.expectedCloseDate),
      'short description' => DR_Rules.tidy(draft.description)
    };
    List<String> missing = new List<String>();
    for (String label : needed.keySet()) {
      if (needed.get(label) == '') {
        missing.add(label);
      }
    }
    if (!missing.isEmpty()) {
      throw new DR_Rules.RefusalException(
        'Still needed: ' + String.join(missing, ', ') + '.'
      );
    }
  }

  private static String checkLength(
    String value,
    Integer maxLength,
    String label
  ) {
    String tidied = DR_Rules.tidy(value);
    if (tidied.length() > maxLength) {
      throw new DR_Rules.RefusalException(
        label + ' can have up to ' + maxLength + ' characters.'
      );
    }
    return tidied;
  }

  private static Decimal toAmount(String value) {
    String digits = DR_Rules.tidy(value).deleteWhitespace();
    if (Pattern.matches('\\d{1,3}(,\\d{3})+(\\.\\d{1,2})?', digits)) {
      digits = digits.remove(',');
    }
    if (!Pattern.matches('\\d{1,15}(\\.\\d{1,2})?', digits)) {
      throw new DR_Rules.RefusalException(
        'The estimated value needs to be one number, for example 25000.'
      );
    }
    Decimal amount = Decimal.valueOf(digits);
    if (amount <= 0 || amount > MAX_VALUE) {
      throw new DR_Rules.RefusalException(
        'The estimated value needs to be more than zero and realistic.'
      );
    }
    return amount.setScale(2);
  }

  private static String toCurrency(String value) {
    String code = DR_Rules.tidy(value).toUpperCase();
    List<String> allowed = DR_Rules.getCurrencies();
    if (!allowed.contains(code)) {
      throw new DR_Rules.RefusalException(
        'The currency needs to be one of: ' + String.join(allowed, ', ') + '.'
      );
    }
    return code;
  }

  private static Date toCloseDate(String value) {
    Date day;
    try {
      if (Pattern.matches('\\d{4}-\\d{2}-\\d{2}', (value ?? '').trim())) {
        day = Date.valueOf(value.trim());
      }
    } catch (TypeException notADate) {
      day = null;
    }
    // Date.valueOf turns 2031-02-31 into a day in March.
    if (day == null || String.valueOf(day) != value.trim()) {
      throw new DR_Rules.RefusalException(
        'The expected close date needs to be a full date with day, month and year.'
      );
    }
    if (day < Date.today() || day > Date.today().addYears(MAX_YEARS_AHEAD)) {
      throw new DR_Rules.RefusalException(
        'The expected close date needs to be between today and ' +
          MAX_YEARS_AHEAD +
          ' years from now.'
      );
    }
    return day;
  }
}
