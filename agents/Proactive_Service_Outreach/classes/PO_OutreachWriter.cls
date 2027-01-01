/**
 * Prepares customer updates for a service issue, without saving them. The message
 * is the approved wording and nothing else. Used for the draft the user sees, and
 * again when it is saved, so every rule is checked twice.
 */
public with sharing class PO_OutreachWriter {
  public static final String OPTED_OUT = 'Opted out of email';
  public static final String NO_EMAIL = 'No email address';
  private static final String DEFAULT_SUBJECT = 'Service update';

  /** Most drafts, and most skipped customers, in one batch. Tests lower it. */
  @TestVisible
  private static Integer batchLimit = 50;

  /** One request. */
  public class Order {
    public String issueRef;
    /** Who to include and leave out, as the user said it. Ignored if contactIds is set. */
    public String included;
    public String leftOut;
    /** The exact customers to write to, when a shown draft is saved. */
    public Set<Id> contactIds;
  }

  /** One customer in a batch. */
  public class Entry {
    public Id contactId;
    public String label;
    public String reason;
    public String skipReason;
  }

  /** A batch of drafts, or why there is none. */
  public class Batch {
    public String errorMessage = '';
    public PO_Service_Issue__c issue;
    public String subject = '';
    public List<Entry> drafts = new List<Entry>();
    public List<Entry> skips = new List<Entry>();
    public String notes = '';
    private List<PO_Findings.Customer> chosen = new List<PO_Findings.Customer>();

    /**
     * Writes what the user must agree to.
     * @return Issue, subject, message, and every customer with the reason
     */
    public String getProposal() {
      List<String> lines = new List<String>{
        'Issue: ' + issue.Name,
        '',
        'Subject: ' + subject,
        '',
        'Message, the same for every customer:',
        '',
        issue.Customer_Wording__c,
        '',
        'Drafts for ' +
        PO_Text.count(drafts.size(), 'customer') +
        ':'
      };
      for (Entry item : drafts) {
        lines.add('- ' + item.label + ': ' + item.reason);
      }
      if (!skips.isEmpty()) {
        lines.add('');
        lines.add(
          'Skipped, no draft, for ' +
            PO_Text.count(skips.size(), 'customer') +
            ':'
        );
      }
      for (Entry item : skips) {
        lines.add('- ' + item.label + ': ' + item.skipReason.toLowerCase());
      }
      return String.join(lines, '\n');
    }

    /**
     * Lists the customers in the batch.
     * @return Contact Ids of drafts and skipped customers, separated by semicolons
     */
    public String getContactIds() {
      List<String> contactIds = new List<String>();
      for (Entry item : drafts) {
        contactIds.add(item.contactId);
      }
      for (Entry item : skips) {
        contactIds.add(item.contactId);
      }
      return String.join(contactIds, ';');
    }
  }

  /**
   * Prepares batches.
   * @param orders What to prepare
   * @return One batch for each order
   * @throws PO_Text.OutreachException if email opt-out can't be read
   */
  public static List<Batch> write(List<Order> orders) {
    List<String> references = new List<String>();
    for (Order item : orders) {
      references.add(item.issueRef);
    }
    List<Batch> batches = new List<Batch>();
    List<PO_Service_Issue__c> issues = new List<PO_Service_Issue__c>();
    for (PO_IssueFinder.Match match : PO_IssueFinder.find(references)) {
      Batch result = new Batch();
      result.issue = match.record;
      result.errorMessage = match.errorMessage == ''
        ? getProblem(match.record)
        : match.errorMessage;
      if (result.errorMessage == '') {
        result.subject = match.record.Customer_Subject__c ?? DEFAULT_SUBJECT;
        issues.add(match.record);
      }
      batches.add(result);
    }
    Map<Id, PO_Findings> findingsById = PO_CustomerFinder.find(
      issues,
      getContactIds(orders)
    );
    for (Integer i = 0; i < batches.size(); i++) {
      if (batches[i].errorMessage == '') {
        chooseCustomers(
          batches[i],
          orders[i],
          findingsById.get(batches[i].issue.Id)
        );
      }
    }
    fill(batches, findingsById);
    return batches;
  }

  /** Blank if customers may be told about this issue. */
  private static String getProblem(PO_Service_Issue__c issue) {
    if (issue.Status__c != PO_IssueFinder.ACTIVE) {
      return 'This issue is not active, so no update can be prepared.';
    }
    if (!PO_IssueFinder.hasApprovedWording(issue)) {
      return 'This issue has no approved customer wording yet. The person who manages the issue must add and approve it first.';
    }
    return PO_CustomerFinder.describeRules(issue) == ''
      ? PO_CustomerFinder.NO_RULES
      : '';
  }

  /** Null unless every order names its exact customers. */
  private static Set<Id> getContactIds(List<Order> orders) {
    Set<Id> contactIds = new Set<Id>();
    for (Order item : orders) {
      if (item.contactIds == null) {
        return null;
      }
      contactIds.addAll(item.contactIds);
    }
    return contactIds;
  }

  private static void chooseCustomers(
    Batch result,
    Order item,
    PO_Findings findings
  ) {
    if (!findings.isReadable) {
      result.errorMessage = PO_Text.UNAVAILABLE;
      return;
    }
    if (item.contactIds != null) {
      for (PO_Findings.Customer person : findings.customers) {
        if (item.contactIds.contains(person.contactId)) {
          result.chosen.add(person);
        }
      }
      return;
    }
    if (findings.customers.isEmpty()) {
      result.errorMessage =
        'No affected customers were found. ' +
        findings.getGaps().replace('\n', ' ');
      return;
    }
    try {
      result.chosen = PO_Selection.choose(
        findings.customers,
        item.included,
        item.leftOut
      );
    } catch (PO_Text.OutreachException e) {
      result.errorMessage = e.getMessage();
    }
  }

  private static void fill(
    List<Batch> batches,
    Map<Id, PO_Findings> findingsById
  ) {
    Set<Id> contactIds = new Set<Id>();
    Set<String> keys = new Set<String>();
    for (Batch item : batches) {
      for (PO_Findings.Customer person : item.chosen) {
        contactIds.add(person.contactId);
        keys.add(PO_SafetyChecks.getDraftKey(item.issue.Id, person.contactId));
        keys.add(PO_SafetyChecks.getSkipKey(item.issue.Id, person.contactId));
      }
    }
    Map<Id, String> skipReasons = getSkipReasons(contactIds);
    Set<String> usedKeys = PO_SafetyChecks.getUsedKeys(keys);
    for (Batch item : batches) {
      if (item.errorMessage == '') {
        sortCustomers(
          item,
          findingsById.get(item.issue.Id),
          skipReasons,
          usedKeys
        );
      }
    }
  }

  /**
   * Reads email address and opt-out. Without access nothing is prepared: guessing
   * could write to someone who opted out.
   */
  private static Map<Id, String> getSkipReasons(Set<Id> contactIds) {
    Map<Id, String> skipReasons = new Map<Id, String>();
    if (contactIds.isEmpty()) {
      return skipReasons;
    }
    try {
      for (Contact person : [
        SELECT Email, HasOptedOutOfEmail
        FROM Contact
        WHERE Id IN :contactIds
        WITH USER_MODE
      ]) {
        String reason = String.isBlank(person.Email) ? NO_EMAIL : '';
        skipReasons.put(
          person.Id,
          person.HasOptedOutOfEmail ? OPTED_OUT : reason
        );
      }
    } catch (QueryException noAccess) {
      throw new PO_Text.OutreachException(
        'Email addresses and email opt-out could not be read, so no update can be prepared. Ask your Salesforce administrator for the Service Outreach Access permission set.',
        noAccess
      );
    }
    return skipReasons;
  }

  private static void sortCustomers(
    Batch result,
    PO_Findings findings,
    Map<Id, String> skipReasons,
    Set<String> usedKeys
  ) {
    Integer alreadyPrepared = 0;
    Integer skippedBefore = 0;
    Integer notRecorded = 0;
    Integer leftForLater = 0;
    for (PO_Findings.Customer person : result.chosen) {
      // A contact whose preferences did not come back counts as opted out.
      String skipReason = skipReasons.get(person.contactId) ?? OPTED_OUT;
      Id issueId = result.issue.Id;
      if (
        usedKeys.contains(
          PO_SafetyChecks.getDraftKey(issueId, person.contactId)
        )
      ) {
        alreadyPrepared++;
      } else if (skipReason == '' && result.drafts.size() < batchLimit) {
        result.drafts.add(toEntry(person, skipReason));
      } else if (skipReason == '') {
        leftForLater++;
      } else if (
        usedKeys.contains(PO_SafetyChecks.getSkipKey(issueId, person.contactId))
      ) {
        skippedBefore++;
      } else if (result.skips.size() < batchLimit) {
        result.skips.add(toEntry(person, skipReason));
      } else {
        notRecorded++;
      }
    }
    List<String> lines = new List<String>{
      'Found for this issue: ' +
      findings.getTotal() +
      '. Chosen: ' +
      result.chosen.size() +
      '.'
    };
    addCount(lines, alreadyPrepared, 'already has an update prepared');
    addCount(
      lines,
      skippedBefore,
      'was skipped before and still can not be emailed'
    );
    addCount(
      lines,
      notRecorded,
      'more can not be emailed, and is left for a later batch'
    );
    addCount(
      lines,
      leftForLater,
      'left for a later batch, because one batch holds ' +
        batchLimit +
        ' drafts'
    );
    lines.add(findings.getGaps());
    result.notes = String.join(lines, '\n');
    if (result.drafts.isEmpty()) {
      result.errorMessage = describeNoDrafts(
        result,
        alreadyPrepared,
        skippedBefore + notRecorded
      );
    }
  }

  private static void addCount(
    List<String> lines,
    Integer quantity,
    String meaning
  ) {
    if (quantity > 0) {
      lines.add('Not in this batch (' + meaning + '): ' + quantity + '.');
    }
  }

  private static String describeNoDrafts(
    Batch result,
    Integer alreadyPrepared,
    Integer otherSkips
  ) {
    if (result.chosen.isEmpty()) {
      return 'No customer is left to write to.';
    }
    Integer cannotEmail = result.skips.size() + otherSkips;
    List<String> reasons = new List<String>();
    if (alreadyPrepared > 0) {
      reasons.add(alreadyPrepared + ' already had an update prepared');
    }
    if (cannotEmail > 0) {
      reasons.add(cannotEmail + ' opted out of email or had no email address');
    }
    return 'There is nobody to prepare an update for. Of ' +
      PO_Text.count(result.chosen.size(), 'chosen customer') +
      ', ' +
      String.join(reasons, ' and ') +
      '.';
  }

  private static Entry toEntry(PO_Findings.Customer person, String skipReason) {
    Entry item = new Entry();
    item.contactId = person.contactId;
    item.label = person.getLabel();
    item.reason = person.getReason();
    item.skipReason = skipReason;
    return item;
  }
}
