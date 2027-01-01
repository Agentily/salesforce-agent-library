/**
 * What was found for one service issue: the customers it may affect, why each of
 * them is included, and what is missing from the list. Filled by PO_CustomerFinder.
 */
public with sharing class PO_Findings {
  private static final Integer MAX_LABEL_LENGTH = 50;
  private static final Integer MAX_REASON_LENGTH = 255;

  /** Most records read for each rule. Tests lower it. */
  @TestVisible
  private static Integer scanLimit = 2000;

  /** The rules, strongest first. */
  public enum MatchRule {
    CASE_ON_PRODUCT,
    CASE_WITH_KEYWORD,
    PRODUCT_ASSET
  }

  /** One affected customer, and why. */
  public class Customer implements Comparable {
    public Id contactId;
    public String name = '';
    public String accountName = '';
    private Map<MatchRule, List<String>> evidenceByRule = new Map<MatchRule, List<String>>();

    private Customer(Id contactId) {
      this.contactId = contactId;
    }

    private void addEvidence(MatchRule rule, String evidence) {
      if (!evidenceByRule.containsKey(rule)) {
        evidenceByRule.put(rule, new List<String>());
      }
      evidenceByRule.get(rule).add(evidence);
    }

    /**
     * Explains the match.
     * @return Each rule that matched, with its first record and how many more
     */
    public String getReason() {
      List<String> parts = new List<String>();
      for (MatchRule rule : MatchRule.values()) {
        if (evidenceByRule.containsKey(rule)) {
          List<String> evidence = evidenceByRule.get(rule);
          parts.add(
            evidence[0] +
            (evidence.size() > 1
              ? ' and ' + (evidence.size() - 1) + ' more'
              : '')
          );
        }
      }
      return String.join(parts, '; ').abbreviate(MAX_REASON_LENGTH);
    }

    /**
     * Gives the customer's label.
     * @return Name, and account in brackets if there is one
     */
    public String getLabel() {
      return PO_Text.toLine(name, MAX_LABEL_LENGTH) +
        (accountName == ''
          ? ''
          : ' (' + PO_Text.toLine(accountName, MAX_LABEL_LENGTH) + ')');
    }

    /**
     * Orders by strongest rule, then name, then Id.
     * @param other Another customer
     * @return Negative if this customer comes first
     */
    public Integer compareTo(Object other) {
      return getSortKey().compareTo(((Customer) other).getSortKey());
    }

    private String getSortKey() {
      Integer strongest = MatchRule.values().size();
      for (MatchRule rule : evidenceByRule.keySet()) {
        strongest = Math.min(strongest, rule.ordinal());
      }
      return strongest + name.toLowerCase() + contactId;
    }
  }

  public List<Customer> customers = new List<Customer>();
  public Boolean isCutOff = false;
  public Boolean isReadable = false;
  private Integer hiddenContacts = 0;
  private Set<Id> casesWithoutContact = new Set<Id>();
  private Set<Id> assetsWithoutContact = new Set<Id>();
  private List<String> unreadRules = new List<String>();
  private Map<Id, Customer> customersById = new Map<Id, Customer>();

  /**
   * Gives the reading limit.
   * @return Most records to read for each rule
   */
  public static Integer getScanLimit() {
    return scanLimit;
  }

  /**
   * Adds one record that matched a rule.
   * @param record The case or asset, with its ContactId
   * @param rule The rule
   * @param evidence The reason in plain words
   */
  public void addMatch(SObject record, MatchRule rule, String evidence) {
    Id contactId = (Id) record.get('ContactId');
    if (contactId == null) {
      (rule == MatchRule.PRODUCT_ASSET
          ? assetsWithoutContact
          : casesWithoutContact)
        .add(record.Id);
      return;
    }
    if (!customersById.containsKey(contactId)) {
      customersById.put(contactId, new Customer(contactId));
    }
    customersById.get(contactId).addEvidence(rule, evidence);
  }

  /**
   * Records how reading for one rule went.
   * @param isRead Whether the user may read these records
   * @param isOverLimit Whether there were more than the limit
   * @param recordsInWords What was read, in plain words
   */
  public void noteReading(
    Boolean isRead,
    Boolean isOverLimit,
    String recordsInWords
  ) {
    isReadable = isReadable || isRead;
    isCutOff = isCutOff || isOverLimit;
    if (!isRead) {
      unreadRules.add(recordsInWords);
    }
  }

  /**
   * Lists the contacts that matched.
   * @return Ids, including contacts the user may have no access to
   */
  public Set<Id> getMatchedContactIds() {
    return customersById.keySet();
  }

  /**
   * Fills the customer list, in a fixed order.
   * @param contactsById Contacts the user can see; the others are only counted
   */
  public void setContacts(Map<Id, Contact> contactsById) {
    for (Customer person : customersById.values()) {
      Contact record = contactsById.get(person.contactId);
      if (record == null) {
        hiddenContacts++;
      } else {
        person.name = record.Name;
        person.accountName = record.Account?.Name ?? '';
        customers.add(person);
      }
    }
    customers.sort();
  }

  /**
   * Writes the total.
   * @return For example "3 customers", or "at least 3 customers" if cut off
   */
  public String getTotal() {
    return (isCutOff ? 'at least ' : '') +
      PO_Text.count(customers.size(), 'customer');
  }

  /**
   * Says what is missing from the list.
   * @return One line for each gap, and always the general reminder
   */
  public String getGaps() {
    List<String> lines = new List<String>();
    if (isCutOff) {
      lines.add(
        'Cut off: at least one rule matched more than ' +
          scanLimit +
          ' records. Only the oldest ' +
          scanLimit +
          ' were read.'
      );
    }
    for (String unreadRule : unreadRules) {
      lines.add('Not read: you have no access to ' + unreadRule + '.');
    }
    if (!casesWithoutContact.isEmpty()) {
      lines.add(
        'Not listed: ' +
          PO_Text.count(casesWithoutContact.size(), 'matching case') +
          ' without a contact.'
      );
    }
    if (!assetsWithoutContact.isEmpty()) {
      lines.add(
        'Not listed: ' +
          PO_Text.count(assetsWithoutContact.size(), 'matching asset') +
          ' without a contact.'
      );
    }
    if (hiddenContacts > 0) {
      lines.add(
        'Not listed: ' +
          PO_Text.count(hiddenContacts, 'matching contact') +
          ' you have no access to.'
      );
    }
    lines.add(PO_Text.INCOMPLETE);
    return String.join(lines, '\n');
  }
}
