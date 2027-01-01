/**
 * The registration rules, in one place. Used when a registration is proposed and
 * again when it is saved.
 *
 * `without sharing` + SYSTEM_MODE: the agent user has no access to assets, and a
 * serial number must be checked against every asset. What is found about another
 * customer never leaves this class.
 */
public without sharing class WP_RegistrationChecker {
  /** Says nothing about why, so it never tells that someone else registered it. */
  public static final String NEEDS_PERSON = 'This registration could not be completed here. A person can look into it.';
  private static final Integer MIN_SERIAL_LENGTH = 4;
  private static final Integer MAX_SERIAL_LENGTH = 60;
  private static final Integer MAX_AGE_YEARS = 50;
  private static final String SERIAL_PATTERN = '[A-Z0-9][A-Z0-9\\-/._]*[A-Z0-9]';

  /** One registration to check. */
  public class Registration {
    /** Verified contact Id from the session. */
    public String contactId;
    /** Serial number as typed. */
    public String serialNumber;
    /** Product name, code or Id. */
    public String productRef;
    /** Purchase date, yyyy-MM-dd. */
    public String purchaseDate;
  }

  /** The result of one check. */
  public class Proposal {
    /** The asset to save, or null if it can't be saved. */
    public Asset record;
    /** What would be saved, for the customer to agree to. */
    public String summary = '';
    /** Why it can't be saved, in words for the customer. Empty if it can. */
    public String errorMessage = '';
  }

  /**
   * Checks registrations without saving anything.
   * @param registrations What the customers want to register
   * @return One proposal for each registration, in the same order
   */
  public static List<Proposal> check(List<Registration> registrations) {
    Set<Id> contactIds = new Set<Id>();
    Set<String> serialForms = new Set<String>();
    Set<String> serialKeys = new Set<String>();
    Set<String> serialPatterns = new Set<String>();
    List<String> productRefs = new List<String>();
    for (Registration item : registrations) {
      contactIds.add(WP_Text.toId(item.contactId, Contact.SObjectType));
      productRefs.add(item.productRef);
      if (String.isNotBlank(item.serialNumber)) {
        serialForms.add(item.serialNumber.trim());
        serialForms.add(cleanSerial(item.serialNumber));
        serialForms.add(toKey(item.serialNumber));
        serialKeys.add(toKey(item.serialNumber));
        serialPatterns.add(toPattern(item.serialNumber));
      }
    }
    contactIds.remove(null);
    serialForms.remove('');
    serialKeys.remove('');
    serialPatterns.remove('');
    Map<Id, Contact> customers = new Map<Id, Contact>(
      [
        SELECT Id, Name, AccountId
        FROM Contact
        WHERE Id IN :contactIds
        WITH SYSTEM_MODE
      ]
    );
    Map<String, Set<Id>> ownersByKey = findOwners(
      serialForms,
      serialKeys,
      serialPatterns
    );
    List<WP_ProductFinder.Match> matches = WP_ProductFinder.find(productRefs);
    List<Proposal> proposals = new List<Proposal>();
    for (Integer i = 0; i < registrations.size(); i++) {
      Registration item = registrations[i];
      proposals.add(
        checkOne(
          item,
          customers.get(WP_Text.toId(item.contactId, Contact.SObjectType)),
          matches[i],
          ownersByKey.get(toKey(item.serialNumber))
        )
      );
    }
    return proposals;
  }

  private static Proposal checkOne(
    Registration item,
    Contact customer,
    WP_ProductFinder.Match match,
    Set<Id> ownerIds
  ) {
    Proposal result = new Proposal();
    Date purchased = toDate(item.purchaseDate);
    String serial = cleanSerial(item.serialNumber);
    if (customer == null) {
      result.errorMessage = WP_Text.NO_CUSTOMER;
      return result;
    }
    result.errorMessage = findProblem(item, serial, purchased, match);
    if (result.errorMessage != '') {
      return result;
    }
    // Salesforce refuses an asset for a contact that has no account.
    if (customer.AccountId == null) {
      result.errorMessage = NEEDS_PERSON;
      return result;
    }
    if (ownerIds != null) {
      result.errorMessage = ownerIds.contains(customer.Id)
        ? 'You have already registered serial number ' + serial + '.'
        : NEEDS_PERSON;
      return result;
    }
    result.summary =
      'Product: ' +
      WP_ProductFinder.describe(match.product) +
      '\nSerial number: ' +
      serial +
      '\nPurchase date: ' +
      WP_Text.formatDate(purchased) +
      '\nRegistered to: ' +
      customer.Name;
    result.record = new Asset(
      Name = match.product.Name,
      Product2Id = match.product.Id,
      SerialNumber = serial,
      WP_Serial_Key__c = toKey(serial),
      PurchaseDate = purchased,
      ContactId = customer.Id,
      AccountId = customer.AccountId,
      Status = 'Registered',
      Description = 'Registered by the customer through the AI agent. The serial number and purchase date are as the customer gave them. Nobody has checked proof of purchase.'
    );
    return result;
  }

  private static String findProblem(
    Registration item,
    String serial,
    Date purchased,
    WP_ProductFinder.Match match
  ) {
    List<String> missing = new List<String>();
    if (String.isBlank(item.productRef)) {
      missing.add('the product name or code');
    }
    if (String.isBlank(item.serialNumber)) {
      missing.add('the serial number');
    }
    if (String.isBlank(item.purchaseDate)) {
      missing.add('the purchase date');
    }
    if (!missing.isEmpty()) {
      return 'Still needed: ' + String.join(missing, ', ') + '.';
    }
    if (!isSerial(serial)) {
      return 'That does not look like a serial number. It should have 4 to 60 letters and digits, with at least one digit.';
    }
    if (purchased == null) {
      return 'The purchase date was not clear. Give the day, month and year.';
    }
    if (purchased > Date.today()) {
      return 'The purchase date can\'t be in the future. Today is ' +
        WP_Text.formatDate(Date.today()) +
        '.';
    }
    if (purchased < Date.today().addYears(-MAX_AGE_YEARS)) {
      return 'The purchase date is too long ago. Check the year.';
    }
    return match.errorMessage;
  }

  // Key to the contacts that hold it. An asset without a contact adds null, so it still blocks.
  private static Map<String, Set<Id>> findOwners(
    Set<String> serialForms,
    Set<String> serialKeys,
    Set<String> serialPatterns
  ) {
    Map<String, Set<Id>> ownersByKey = new Map<String, Set<Id>>();
    if (serialKeys.isEmpty()) {
      return ownersByKey;
    }
    for (Asset existing : [
      SELECT ContactId, SerialNumber, WP_Serial_Key__c
      FROM Asset
      WHERE
        SerialNumber IN :serialForms
        OR WP_Serial_Key__c IN :serialKeys
        OR (WP_Serial_Key__c = NULL
        AND SerialNumber LIKE :serialPatterns)
      WITH SYSTEM_MODE
    ]) {
      for (
        String key : new Set<String>{
          toKey(existing.SerialNumber),
          toKey(existing.WP_Serial_Key__c)
        }
      ) {
        if (!ownersByKey.containsKey(key)) {
          ownersByKey.put(key, new Set<Id>());
        }
        ownersByKey.get(key).add(existing.ContactId);
      }
    }
    return ownersByKey;
  }

  private static Boolean isSerial(String serial) {
    return serial.length() <= MAX_SERIAL_LENGTH &&
      toKey(serial).length() >= MIN_SERIAL_LENGTH &&
      serial.containsAny('0123456789') &&
      Pattern.matches(SERIAL_PATTERN, serial);
  }

  private static String cleanSerial(String raw) {
    return raw == null ? '' : raw.deleteWhitespace().toUpperCase();
  }

  private static String toKey(String raw) {
    return cleanSerial(raw).replaceAll('[^A-Z0-9]', '');
  }

  // Finds serial numbers that were stored with other spaces or dashes: WPK1001 becomes WPK%1001.
  // It can match too much, so the keys are compared afterwards.
  private static String toPattern(String raw) {
    return cleanSerial(raw)
      .replaceAll('[^A-Z0-9]+', '%')
      .replaceAll('([A-Z])([0-9])', '$1%$2')
      .replaceAll('([0-9])([A-Z])', '$1%$2')
      .removeStart('%');
  }

  // Strict, because Date.valueOf turns 31 June into 1 July.
  private static Date toDate(String raw) {
    if (
      String.isBlank(raw) ||
      !Pattern.matches('\\d{4}-\\d{2}-\\d{2}', raw.trim())
    ) {
      return null;
    }
    List<String> parts = raw.trim().split('-');
    Integer year = Integer.valueOf(parts[0]);
    Integer month = Integer.valueOf(parts[1]);
    Integer day = Integer.valueOf(parts[2]);
    if (
      year < 1900 ||
      month < 1 ||
      month > 12 ||
      day < 1 ||
      day > Date.daysInMonth(year, month)
    ) {
      return null;
    }
    return Date.newInstance(year, month, day);
  }
}
