/**
 * Finds the customer and the case a complaint is about, among the records the
 * user can see. Never guesses: if several fit, it returns the choices.
 */
public with sharing class CH_CustomerFinder {
  private static final Integer MAX_CHOICES = 5;
  private static final Integer MAX_MATCHES = 2000;
  private static final Integer MIN_LENGTH = 2;
  private static final Integer CASE_NUMBER_LENGTH = 8;

  /** The customer and case found, or why they were not. */
  public class Match {
    public Contact person;
    public Account company;
    public Case relatedCase;
    public String errorMessage = '';

    /**
     * Names the customer.
     * @return The contact with their account, or the account
     */
    public String getLabel() {
      if (person == null) {
        return company?.Name ?? '';
      }
      return person.Name +
        (person.AccountId == null ? '' : ' (' + person.Account.Name + ')');
    }

    /**
     * Gives the customer's record Id.
     * @return The contact's Id, or else the account's
     */
    public Id getCustomerId() {
      return person?.Id ?? company?.Id;
    }
  }

  /**
   * Finds customers and cases.
   * @param customerRefs Names, emails or record Ids; blank to use the customer on the case
   * @param caseRefs Case numbers or record Ids; blank for none
   * @return One match for each position
   */
  public static List<Match> find(
    List<String> customerRefs,
    List<String> caseRefs
  ) {
    Map<String, Case> casesByRef = loadCases(caseRefs);
    Set<Id> recordIds = new Set<Id>();
    Set<String> exact = new Set<String>();
    Set<String> patterns = new Set<String>();
    for (Integer i = 0; i < customerRefs.size(); i++) {
      String wanted = resolve(
        customerRefs[i],
        casesByRef.get(toCaseKey(caseRefs[i]))
      );
      if (isCustomerId(wanted)) {
        recordIds.add((Id) wanted);
      } else if (wanted.length() >= MIN_LENGTH) {
        exact.add(wanted);
        patterns.add('%' + escapeWildcards(wanted) + '%');
      }
    }
    Map<Id, Contact> people = new Map<Id, Contact>();
    Map<Id, Account> companies = new Map<Id, Account>();
    if (!recordIds.isEmpty() || !exact.isEmpty()) {
      // Exact matches are read apart, so that the limit can't cut them off.
      people.putAll(
        [
          SELECT Id, Name, Email, AccountId, Account.Name
          FROM Contact
          WHERE Id IN :recordIds OR Name IN :exact OR Email IN :exact
          WITH USER_MODE
          LIMIT :MAX_MATCHES
        ]
      );
      companies.putAll(
        [
          SELECT Id, Name
          FROM Account
          WHERE Id IN :recordIds OR Name IN :exact
          WITH USER_MODE
          LIMIT :MAX_MATCHES
        ]
      );
    }
    if (!patterns.isEmpty()) {
      people.putAll(
        [
          SELECT Id, Name, Email, AccountId, Account.Name
          FROM Contact
          WHERE Name LIKE :patterns
          WITH USER_MODE
          ORDER BY Name, Id
          LIMIT :MAX_MATCHES
        ]
      );
      companies.putAll(
        [
          SELECT Id, Name
          FROM Account
          WHERE Name LIKE :patterns
          WITH USER_MODE
          ORDER BY Name, Id
          LIMIT :MAX_MATCHES
        ]
      );
    }
    List<Match> matches = new List<Match>();
    for (Integer i = 0; i < customerRefs.size(); i++) {
      String caseKey = toCaseKey(caseRefs[i]);
      Case found = casesByRef.get(caseKey);
      Match result = new Match();
      if (caseKey != '' && found == null) {
        result.errorMessage = 'No case with that number was found among those you can see.';
      } else {
        result = choose(resolve(customerRefs[i], found), people, companies);
        result.relatedCase = found;
        checkCase(result);
      }
      matches.add(result);
    }
    return matches;
  }

  private static Match choose(
    String wanted,
    Map<Id, Contact> people,
    Map<Id, Account> companies
  ) {
    Match result = new Match();
    if (wanted.length() < MIN_LENGTH) {
      result.errorMessage = 'Who complained? Give the name or email of the contact, the account name, or a case number.';
      return result;
    }
    List<Match> exact = new List<Match>();
    List<Match> partial = new List<Match>();
    for (Contact person : people.values()) {
      Match candidate = new Match();
      candidate.person = person;
      if (
        person.Name.equalsIgnoreCase(wanted) ||
        wanted.equalsIgnoreCase(person.Email) ||
        isSameId(person.Id, wanted)
      ) {
        exact.add(candidate);
      } else if (person.Name.containsIgnoreCase(wanted)) {
        partial.add(candidate);
      }
    }
    for (Account company : companies.values()) {
      Match candidate = new Match();
      candidate.company = company;
      if (
        company.Name.equalsIgnoreCase(wanted) || isSameId(company.Id, wanted)
      ) {
        exact.add(candidate);
      } else if (company.Name.containsIgnoreCase(wanted)) {
        partial.add(candidate);
      }
    }
    List<Match> fitting = exact.isEmpty() ? partial : exact;
    if (fitting.size() == 1) {
      return fitting[0];
    }
    result.errorMessage = fitting.isEmpty()
      ? 'No contact or account with that name, email or Id was found among those you can see.'
      : describeChoices(fitting);
    return result;
  }

  private static void checkCase(Match result) {
    Case found = result.relatedCase;
    if (result.errorMessage != '' || found == null) {
      return;
    }
    Id companyId = result.company?.Id ?? result.person?.AccountId;
    Boolean isOtherPerson =
      result.person != null &&
      found.ContactId != null &&
      found.ContactId != result.person.Id;
    Boolean isOtherCompany =
      found.AccountId != null &&
      companyId != null &&
      found.AccountId != companyId;
    if (isOtherPerson || isOtherCompany) {
      result.errorMessage =
        'Case ' +
        found.CaseNumber +
        ' belongs to another customer. Check the case number, or leave the case out.';
    }
  }

  private static String describeChoices(List<Match> fitting) {
    List<String> choices = new List<String>();
    for (Integer i = 0; i < Math.min(MAX_CHOICES, fitting.size()); i++) {
      choices.add(
        (fitting[i].person == null ? 'account ' : 'contact ') +
          fitting[i].getLabel() +
          ', Id ' +
          fitting[i].getCustomerId()
      );
    }
    return 'More than one customer fits: ' +
      String.join(choices, '; ') +
      (fitting.size() > MAX_CHOICES ? '; and others' : '') +
      '. Which one? Give the full name, the email or the Id.';
  }

  private static Map<String, Case> loadCases(List<String> caseRefs) {
    Set<Id> caseIds = new Set<Id>();
    Set<String> caseNumbers = new Set<String>();
    for (String reference : caseRefs) {
      String wanted = toCaseKey(reference);
      if (isIdOf(wanted, Case.SObjectType)) {
        caseIds.add((Id) wanted);
      } else if (wanted != '') {
        caseNumbers.add(wanted);
      }
    }
    Map<String, Case> found = new Map<String, Case>();
    if (caseIds.isEmpty() && caseNumbers.isEmpty()) {
      return found;
    }
    for (Case record : [
      SELECT Id, CaseNumber, ContactId, AccountId
      FROM Case
      WHERE Id IN :caseIds OR CaseNumber IN :caseNumbers
      WITH USER_MODE
      LIMIT :MAX_MATCHES
    ]) {
      found.put(record.Id, record);
      found.put(record.CaseNumber, record);
    }
    return found;
  }

  // "#1234" and "1234" both mean case 00001234.
  private static String toCaseKey(String reference) {
    String wanted = CH_TextRules.clean(reference).removeStart('#').trim();
    if (isIdOf(wanted, Case.SObjectType)) {
      return (String) ((Id) wanted);
    }
    return wanted.isNumeric() && wanted.length() < CASE_NUMBER_LENGTH
      ? wanted.leftPad(CASE_NUMBER_LENGTH, '0')
      : wanted;
  }

  private static String resolve(String customerRef, Case relatedCase) {
    String wanted = CH_TextRules.clean(customerRef);
    return wanted == '' &&
      relatedCase != null
      ? (String) (relatedCase.ContactId ?? relatedCase.AccountId) ?? ''
      : wanted;
  }

  private static Boolean isCustomerId(String value) {
    return isIdOf(value, Contact.SObjectType) ||
      isIdOf(value, Account.SObjectType);
  }

  private static Boolean isIdOf(String value, SObjectType wantedType) {
    return value.startsWith(
        wantedType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix()
      ) && value instanceof Id;
  }

  private static Boolean isSameId(Id recordId, String wanted) {
    return wanted instanceof Id && (Id) wanted == recordId;
  }

  private static String escapeWildcards(String value) {
    return value.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_');
  }
}
