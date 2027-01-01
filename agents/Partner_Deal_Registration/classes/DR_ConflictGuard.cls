/**
 * The only elevated-access class of Partner_Deal_Registration.
 *
 * Why `without sharing` and SYSTEM_MODE: a conflict can be a registration, an
 * account or an opportunity that the agent user must not be able to open.
 *
 * What keeps it safe:
 *  - callers get only true (needs review) or false (no conflict found), never a
 *    record, a name, a count or a reason;
 *  - the true reason is written here to Channel_Review_Note__c, which the agent
 *    user has no access to. It holds record Ids, so staff still see only the
 *    records that they have access to;
 *  - it changes nothing except that note, and the status Submitted to Needs Review.
 */
public without sharing class DR_ConflictGuard {
  private static final Integer MAX_ROWS = 200;
  private static final Integer MAX_LISTED = 10;
  private static final Integer MIN_NAME_IN_TITLE = 4;

  /**
   * Checks a deal that is not saved yet.
   * @param deal A checked deal
   * @return Whether the channel team needs to review it
   */
  public static Boolean needsReview(DR_Deal deal) {
    return !findReasons(deal.customerDomain, deal.customerKey, null).isEmpty();
  }

  /**
   * Checks a saved deal again, and records the reasons for staff.
   * @param registrationId A registration that was just submitted
   * @return Whether the channel team needs to review it
   */
  public static Boolean recordOutcome(Id registrationId) {
    DR_Deal_Registration__c registration = [
      SELECT Customer_Domain__c, Customer_Key__c
      FROM DR_Deal_Registration__c
      WHERE Id = :registrationId AND Status__c = 'Submitted'
      WITH SYSTEM_MODE
      LIMIT 1
    ];
    List<String> reasons = findReasons(
      registration.Customer_Domain__c,
      registration.Customer_Key__c,
      registrationId
    );
    registration.Channel_Review_Note__c =
      'Automatic check when the deal was submitted:\n' +
      (reasons.isEmpty()
        ? 'Nothing similar found.'
        : String.join(reasons, '\n'));
    if (!reasons.isEmpty()) {
      registration.Status__c = 'Needs Review';
    }
    Database.update(registration, AccessLevel.SYSTEM_MODE);
    return !reasons.isEmpty();
  }

  /**
   * Makes other requests for the same partner or customer wait until this one ends.
   * @param names What to lock. Only a hash is stored.
   */
  public static void lock(Set<String> names) {
    List<String> keys = new List<String>();
    for (String name : names) {
      keys.add(
        EncodingUtil.convertToHex(
          Crypto.generateDigest('SHA-256', Blob.valueOf(name))
        )
      );
    }
    // Always in the same order, so that two requests can't block each other.
    keys.sort();
    List<DR_Lock__c> locks = new List<DR_Lock__c>();
    for (String key : keys) {
      locks.add(new DR_Lock__c(Lock_Key__c = key));
    }
    Database.upsert(locks, DR_Lock__c.Lock_Key__c, AccessLevel.SYSTEM_MODE);
  }

  private static List<String> findReasons(
    String domain,
    String customerKey,
    Id ownId
  ) {
    List<String> reasons = new List<String>();
    if (domain == null) {
      reasons.add('No web domain was given, so only the name was compared.');
    }
    // Every word of the name in order. The key holds only letters, digits and spaces.
    String nameWords = customerKey.replace(' ', '%');
    // "-" never occurs in a stored value, so it matches nothing.
    String root = domain == null ? '-' : DR_Domains.getRoot(domain);
    addRegistrations(reasons, domain, root, customerKey, ownId);
    Set<Id> accountIds = addAccounts(
      reasons,
      domain,
      root,
      customerKey,
      nameWords
    );
    addOpportunities(reasons, accountIds, customerKey, nameWords);
    return reasons;
  }

  private static void addRegistrations(
    List<String> reasons,
    String domain,
    String root,
    String customerKey,
    Id ownId
  ) {
    String belowRoot = '%.' + root;
    List<DR_Deal_Registration__c> candidates = [
      SELECT Name, Customer_Domain__c, Customer_Key__c
      FROM DR_Deal_Registration__c
      WHERE
        Id != :ownId
        AND Status__c IN :DR_Registrations.OPEN_STATUSES
        AND (Expiry_Date__c = NULL
        OR Expiry_Date__c >= TODAY)
        AND (Customer_Domain__c = :root
        OR Customer_Domain__c LIKE :belowRoot
        OR Customer_Key__c = :customerKey)
      WITH SYSTEM_MODE
      ORDER BY CreatedDate
      LIMIT :MAX_ROWS
    ];
    List<String> found = new List<String>();
    for (DR_Deal_Registration__c other : candidates) {
      if (
        other.Customer_Key__c == customerKey ||
        DR_Domains.areRelated(other.Customer_Domain__c, domain)
      ) {
        found.add(other.Name);
      }
    }
    addReason(reasons, 'Open registration', found, candidates.size());
  }

  private static Set<Id> addAccounts(
    List<String> reasons,
    String domain,
    String root,
    String customerKey,
    String nameWords
  ) {
    String websitePattern = '%' + root + '%';
    String namePattern = nameWords + '%';
    // A missing domain must not match every website that contains a hyphen.
    List<Account> candidates = domain == null
      ? [
          SELECT Name, Website
          FROM Account
          WHERE Name LIKE :namePattern
          WITH SYSTEM_MODE
          LIMIT :MAX_ROWS
        ]
      : [
          SELECT Name, Website
          FROM Account
          WHERE Website LIKE :websitePattern OR Name LIKE :namePattern
          WITH SYSTEM_MODE
          LIMIT :MAX_ROWS
        ];
    Map<Id, String> found = new Map<Id, String>();
    for (Account candidate : candidates) {
      if (
        DR_Deal.toKey(candidate.Name) == customerKey ||
        DR_Domains.areRelated(DR_Domains.strip(candidate.Website), domain)
      ) {
        found.put(candidate.Id, candidate.Id);
      }
    }
    addReason(reasons, 'Existing account', found.values(), candidates.size());
    return found.keySet();
  }

  private static void addOpportunities(
    List<String> reasons,
    Set<Id> accountIds,
    String customerKey,
    String nameWords
  ) {
    // A very short name would match the title of almost any opportunity.
    String titlePattern = customerKey.length() < MIN_NAME_IN_TITLE
      ? '-'
      : '%' + nameWords + '%';
    List<String> found = new List<String>();
    for (Opportunity candidate : [
      SELECT Id
      FROM Opportunity
      WHERE
        IsClosed = FALSE
        AND (AccountId IN :accountIds
        OR Name LIKE :titlePattern)
      WITH SYSTEM_MODE
      LIMIT :MAX_ROWS
    ]) {
      found.add(candidate.Id);
    }
    addReason(reasons, 'Open opportunity', found, found.size());
  }

  private static void addReason(
    List<String> reasons,
    String label,
    List<String> found,
    Integer compared
  ) {
    for (Integer i = 0; i < Math.min(found.size(), MAX_LISTED); i++) {
      reasons.add(label + ': ' + found[i]);
    }
    if (found.size() > MAX_LISTED) {
      reasons.add(label + ': ' + (found.size() - MAX_LISTED) + ' more');
    }
    // Not everything was compared, so a person has to look.
    if (found.isEmpty() && compared >= MAX_ROWS) {
      reasons.add(label + ': too many similar records to compare');
    }
  }
}
