/**
 * Finds the customers a service issue may affect, as the running user. A
 * customer is a contact who matches at least one rule:
 * 1. an open case on an asset of the issue's product
 * 2. an open case created during the issue, with its keyword in the subject
 * 3. an asset of the issue's product that is not obsolete
 */
public with sharing class PO_CustomerFinder {
  private static final Integer MINIMUM_KEYWORD_LENGTH = 3;
  public static final String NO_RULES = 'This issue has no product and no keyword of 3 or more characters, so there is no way to tell who is affected. The person who manages the issue must add one.';
  private static final Integer MAX_LABEL_LENGTH = 50;
  private static final String OBSOLETE = 'Obsolete';
  private static final String ONLY_CONTACTS = ' AND ContactId IN :contactIds';
  private static final String OPEN_CASES = ' FROM Case WHERE IsClosed = FALSE';
  private static final String OLDEST_FIRST = ' ORDER BY CreatedDate, Id LIMIT :maximum';

  /**
   * Describes the rules that apply to an issue.
   * @param issue The issue
   * @return The rules in plain words, or blank if the issue has none
   */
  public static String describeRules(PO_Service_Issue__c issue) {
    List<String> rules = new List<String>();
    if (issue.Product__c != null) {
      rules.add('an open case on an asset of product ' + issue.Product__r.Name);
    }
    if (hasKeyword(issue)) {
      rules.add(
        'an open case created from ' +
          PO_Text.formatMoment(issue.Start__c) +
          (issue.End__c == null
            ? ' until now'
            : ' to ' + PO_Text.formatMoment(issue.End__c)) +
          ' with "' +
          issue.Keyword__c +
          '" in its subject'
      );
    }
    if (issue.Product__c != null) {
      rules.add(
        'an asset of product ' + issue.Product__r.Name + ' that is not obsolete'
      );
    }
    return String.join(rules, '; or ');
  }

  /**
   * Finds affected customers. Each rule is one query for all issues together.
   * @param issues The issues
   * @param contactIds Look only at these contacts, or null for everyone
   * @return PO_Findings by issue Id, customers in a fixed order
   */
  public static Map<Id, PO_Findings> find(
    List<PO_Service_Issue__c> issues,
    Set<Id> contactIds
  ) {
    Map<Id, PO_Findings> findingsById = new Map<Id, PO_Findings>();
    Map<Id, List<PO_Service_Issue__c>> issuesByProduct = new Map<Id, List<PO_Service_Issue__c>>();
    List<PO_Service_Issue__c> keywordIssues = new List<PO_Service_Issue__c>();
    for (PO_Service_Issue__c issue : issues) {
      if (findingsById.containsKey(issue.Id)) {
        continue;
      }
      findingsById.put(issue.Id, new PO_Findings());
      if (issue.Product__c != null) {
        if (!issuesByProduct.containsKey(issue.Product__c)) {
          issuesByProduct.put(
            issue.Product__c,
            new List<PO_Service_Issue__c>()
          );
        }
        issuesByProduct.get(issue.Product__c).add(issue);
      }
      if (hasKeyword(issue)) {
        keywordIssues.add(issue);
      }
    }
    addCasesOnProduct(issuesByProduct, contactIds, findingsById);
    addCasesWithKeyword(keywordIssues, contactIds, findingsById);
    addAssets(issuesByProduct, contactIds, findingsById);
    addNames(findingsById.values());
    return findingsById;
  }

  private static Boolean hasKeyword(PO_Service_Issue__c issue) {
    return (issue.Keyword__c ?? '').trim().length() >= MINIMUM_KEYWORD_LENGTH;
  }

  private static void addCasesOnProduct(
    Map<Id, List<PO_Service_Issue__c>> issuesByProduct,
    Set<Id> contactIds,
    Map<Id, PO_Findings> findingsById
  ) {
    if (issuesByProduct.isEmpty()) {
      return;
    }
    List<PO_Findings> targets = getTargets(issuesByProduct, findingsById);
    List<Case> cases = (List<Case>) read(
      'SELECT CaseNumber, ContactId, Asset.Product2Id' +
        OPEN_CASES +
        ' AND Asset.Product2Id IN :productIds' +
        (contactIds == null ? '' : ONLY_CONTACTS) +
        OLDEST_FIRST,
      new Map<String, Object>{
        'productIds' => issuesByProduct.keySet(),
        'contactIds' => contactIds
      },
      targets,
      'open cases on assets of the product'
    );
    for (Case record : cases) {
      for (
        PO_Service_Issue__c issue : issuesByProduct.get(record.Asset.Product2Id)
      ) {
        findingsById.get(issue.Id)
          .addMatch(
            record,
            PO_Findings.MatchRule.CASE_ON_PRODUCT,
            'open case ' + record.CaseNumber + ' is on an asset of the product'
          );
      }
    }
  }

  private static void addCasesWithKeyword(
    List<PO_Service_Issue__c> issues,
    Set<Id> contactIds,
    Map<Id, PO_Findings> findingsById
  ) {
    if (issues.isEmpty()) {
      return;
    }
    Set<String> subjectPatterns = new Set<String>();
    List<PO_Findings> targets = new List<PO_Findings>();
    Datetime earliest = issues[0].Start__c;
    for (PO_Service_Issue__c issue : issues) {
      subjectPatterns.add(PO_Text.toContainsPattern(issue.Keyword__c.trim()));
      targets.add(findingsById.get(issue.Id));
      earliest = issue.Start__c < earliest ? issue.Start__c : earliest;
    }
    Datetime latest = getLatestEnd(issues);
    List<Case> cases = (List<Case>) read(
      'SELECT CaseNumber, Subject, ContactId, CreatedDate' +
        OPEN_CASES +
        ' AND CreatedDate >= :earliest AND CreatedDate <= :latest AND Subject LIKE :subjectPatterns' +
        (contactIds == null ? '' : ONLY_CONTACTS) +
        OLDEST_FIRST,
      new Map<String, Object>{
        'earliest' => earliest,
        'latest' => latest,
        'subjectPatterns' => subjectPatterns,
        'contactIds' => contactIds
      },
      targets,
      'open cases created during the issue'
    );
    for (Case record : cases) {
      for (PO_Service_Issue__c issue : issues) {
        if (isInPeriod(record, issue) && hasKeywordInSubject(record, issue)) {
          findingsById.get(issue.Id)
            .addMatch(
              record,
              PO_Findings.MatchRule.CASE_WITH_KEYWORD,
              'open case ' +
                record.CaseNumber +
                ', created ' +
                PO_Text.formatMoment(record.CreatedDate) +
                ', has "' +
                issue.Keyword__c.trim() +
                '" in its subject'
            );
        }
      }
    }
  }

  private static void addAssets(
    Map<Id, List<PO_Service_Issue__c>> issuesByProduct,
    Set<Id> contactIds,
    Map<Id, PO_Findings> findingsById
  ) {
    if (issuesByProduct.isEmpty()) {
      return;
    }
    List<Asset> assets = (List<Asset>) read(
      'SELECT Name, ContactId, Product2Id FROM Asset WHERE Product2Id IN :productIds AND Status != :obsolete' +
        (contactIds == null ? '' : ONLY_CONTACTS) +
        OLDEST_FIRST,
      new Map<String, Object>{
        'productIds' => issuesByProduct.keySet(),
        'obsolete' => OBSOLETE,
        'contactIds' => contactIds
      },
      getTargets(issuesByProduct, findingsById),
      'assets of the product'
    );
    for (Asset record : assets) {
      for (PO_Service_Issue__c issue : issuesByProduct.get(record.Product2Id)) {
        findingsById.get(issue.Id)
          .addMatch(
            record,
            PO_Findings.MatchRule.PRODUCT_ASSET,
            'has asset "' +
              PO_Text.toLine(record.Name, MAX_LABEL_LENGTH) +
              '" of the product'
          );
      }
    }
  }

  /**
   * Runs one rule's query. The text is fixed in this class; every value is bound.
   * If the user may not read the records, the findings say so.
   */
  private static List<SObject> read(
    String query,
    Map<String, Object> binds,
    List<PO_Findings> targets,
    String recordsInWords
  ) {
    binds.put('maximum', PO_Findings.getScanLimit() + 1);
    List<SObject> records = new List<SObject>();
    Boolean isRead = true;
    try {
      records = Database.queryWithBinds(query, binds, AccessLevel.USER_MODE);
    } catch (QueryException noAccess) {
      isRead = false;
    }
    Boolean isOverLimit = records.size() > PO_Findings.getScanLimit();
    if (isOverLimit) {
      records.remove(PO_Findings.getScanLimit());
    }
    for (PO_Findings target : targets) {
      target.noteReading(isRead, isOverLimit, recordsInWords);
    }
    return records;
  }

  private static void addNames(List<PO_Findings> allFindings) {
    Set<Id> matchedIds = new Set<Id>();
    for (PO_Findings findings : allFindings) {
      matchedIds.addAll(findings.getMatchedContactIds());
    }
    if (matchedIds.isEmpty()) {
      return;
    }
    Map<Id, Contact> contactsById = new Map<Id, Contact>(
      [
        SELECT Name, Account.Name
        FROM Contact
        WHERE Id IN :matchedIds
        WITH USER_MODE
      ]
    );
    for (PO_Findings findings : allFindings) {
      findings.setContacts(contactsById);
    }
  }

  private static List<PO_Findings> getTargets(
    Map<Id, List<PO_Service_Issue__c>> issuesByProduct,
    Map<Id, PO_Findings> findingsById
  ) {
    List<PO_Findings> targets = new List<PO_Findings>();
    for (List<PO_Service_Issue__c> issues : issuesByProduct.values()) {
      for (PO_Service_Issue__c issue : issues) {
        targets.add(findingsById.get(issue.Id));
      }
    }
    return targets;
  }

  private static Datetime getLatestEnd(List<PO_Service_Issue__c> issues) {
    Datetime latest = issues[0].Start__c;
    for (PO_Service_Issue__c issue : issues) {
      Datetime ending = issue.End__c ?? Datetime.now();
      latest = ending > latest ? ending : latest;
    }
    return latest;
  }

  private static Boolean isInPeriod(Case record, PO_Service_Issue__c issue) {
    return record.CreatedDate >= issue.Start__c &&
      (issue.End__c == null ||
      record.CreatedDate <= issue.End__c);
  }

  private static Boolean hasKeywordInSubject(
    Case record,
    PO_Service_Issue__c issue
  ) {
    return (record.Subject ?? '').containsIgnoreCase(issue.Keyword__c.trim());
  }
}
