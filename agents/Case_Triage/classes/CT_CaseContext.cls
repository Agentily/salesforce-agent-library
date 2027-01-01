/**
 * Backs Case_Triage action get_context — target: "apex://CT_CaseContext". Read-only.
 * Returns the case, possible duplicates, and the only values the agent may propose.
 */
public with sharing class CT_CaseContext {
  private static final Integer DUPLICATE_DAYS = 30;
  private static final Integer MAX_TEXT = 3000;
  private static final Set<String> COMMON_WORDS = new Set<String>{
    'the',
    'and',
    'for',
    'with',
    'not',
    'from',
    'this',
    'that',
    'have',
    'has',
    'are',
    'was',
    'our',
    'your',
    'can',
    'cannot',
    'case',
    'issue',
    'problem',
    'help',
    'please'
  };

  public class Request {
    @InvocableVariable(
      label='Case Reference'
      description='Case number or record Id'
      required=true
    )
    public String caseRef;
  }
  public class Result {
    @InvocableVariable(label='Case Id' description='Record Id of the case')
    public String caseId;
    @InvocableVariable(
      label='Case Summary'
      description='The case details and current values'
    )
    public String caseSummary = '';
    @InvocableVariable(
      label='Duplicates'
      description='Possible duplicate open cases'
    )
    public String duplicates = '';
    @InvocableVariable(
      label='Allowed Values'
      description='Priorities, types, reasons and queues that can be used'
    )
    public String allowedValues = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the case was found'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Why it failed, if it did'
    )
    public String errorMessage = '';
  }

  /**
   * Fetch one case, its possible duplicates and the allowed triage values.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='CT Case Context'
    description='Fetch one case, its possible duplicates and the allowed triage values'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      Result res = new Result();
      try {
        Case c = find(req.caseRef);
        if (c == null) {
          res.isSuccess = false;
          res.errorMessage =
            'No case found for "' +
            req.caseRef +
            '", or you do not have access to it.';
        } else {
          res.caseId = c.Id;
          res.caseSummary = describeCase(c);
          res.duplicates = findDuplicates(c);
          res.allowedValues = describeAllowed();
          res.isSuccess = true;
        }
      } catch (Exception e) {
        res.isSuccess = false;
        res.errorMessage = 'The case could not be read: ' + safeMessage(e);
      }
      out.add(res);
    }
    return out;
  }

  /** Finds a case by record Id or number. Users often drop the leading zeros. */
  public static Case find(String caseRef) {
    if (String.isBlank(caseRef)) {
      return null;
    }
    String ref = caseRef.trim();
    Id recordId = null;
    if (ref.startsWith('500')) {
      try {
        recordId = Id.valueOf(ref);
      } catch (StringException e) {
        recordId = null;
      }
    }
    String caseNumber = ref.isNumeric() ? ref.leftPad(8, '0') : ref;
    List<Case> found = [
      SELECT
        Id,
        CaseNumber,
        Subject,
        Description,
        Status,
        Priority,
        Type,
        Reason,
        Origin,
        IsClosed,
        IsEscalated,
        CreatedDate,
        SuppliedEmail,
        ContactId,
        Contact.Name,
        AccountId,
        Account.Name,
        OwnerId,
        Owner.Name
      FROM Case
      WHERE Id = :recordId OR CaseNumber = :caseNumber
      WITH USER_MODE
      LIMIT 1
    ];
    return found.isEmpty() ? null : found[0];
  }

  /** Queues that accept cases, by lower-case name. */
  public static Map<String, Group> caseQueues() {
    Map<String, Group> queues = new Map<String, Group>();
    for (QueueSobject q : [
      SELECT QueueId, Queue.Name
      FROM QueueSobject
      WHERE SobjectType = 'Case'
      WITH USER_MODE
      ORDER BY Queue.Name
    ]) {
      queues.put(
        q.Queue.Name.toLowerCase(),
        new Group(Id = q.QueueId, Name = q.Queue.Name)
      );
    }
    return queues;
  }

  private static String describeCase(Case c) {
    return String.join(
      new List<String>{
        'Case number: ' + c.CaseNumber,
        'Subject: ' + orNone(c.Subject),
        'Description: ' + orNone(c.Description).left(MAX_TEXT),
        'Status: ' +
        c.Status +
        (c.IsClosed ? ' (closed)' : ''),
        'Priority: ' + orNone(c.Priority),
        'Type: ' + orNone(c.Type),
        'Reason: ' + orNone(c.Reason),
        'Origin: ' + orNone(c.Origin),
        'Escalated: ' + (c.IsEscalated ? 'yes' : 'no'),
        'Owner: ' + orNone(c.Owner.Name),
        'Contact: ' + orNone(c.Contact.Name),
        'Account: ' + orNone(c.Account.Name),
        'Created: ' + c.CreatedDate.format('yyyy-MM-dd HH:mm')
      },
      '\n'
    );
  }

  /** Recent open cases from the same customer that share words in the subject. */
  private static String findDuplicates(Case c) {
    Boolean knownCustomer =
      c.ContactId != null ||
      c.AccountId != null ||
      String.isNotBlank(c.SuppliedEmail);
    if (!knownCustomer) {
      return 'Not checked: the case has no contact, account or email.';
    }
    Set<String> words = keywords(c.Subject);
    // Empty sets match nothing, so blank values never match other blank values.
    Set<Id> contactIds = new Set<Id>();
    Set<Id> accountIds = new Set<Id>();
    Set<String> emails = new Set<String>();
    if (c.ContactId != null) {
      contactIds.add(c.ContactId);
    }
    if (c.AccountId != null) {
      accountIds.add(c.AccountId);
    }
    if (String.isNotBlank(c.SuppliedEmail)) {
      emails.add(c.SuppliedEmail);
    }
    Datetime since = Datetime.now().addDays(-DUPLICATE_DAYS);
    List<String> lines = new List<String>();
    for (Case other : [
      SELECT CaseNumber, Subject, Status, CreatedDate
      FROM Case
      WHERE
        IsClosed = FALSE
        AND Id != :c.Id
        AND CreatedDate >= :since
        AND (ContactId IN :contactIds
        OR AccountId IN :accountIds
        OR SuppliedEmail IN :emails)
      WITH USER_MODE
      ORDER BY CreatedDate DESC
      LIMIT 200
    ]) {
      Set<String> shared = keywords(other.Subject);
      shared.retainAll(words);
      if (shared.size() >= Math.min(2, words.size()) && !shared.isEmpty()) {
        lines.add(
          other.CaseNumber +
            ' | ' +
            other.Subject +
            ' | ' +
            other.Status +
            ' | created ' +
            other.CreatedDate.format('yyyy-MM-dd')
        );
      }
      if (lines.size() == 5) {
        break;
      }
    }
    return lines.isEmpty()
      ? 'None found in the last ' + DUPLICATE_DAYS + ' days.'
      : String.join(lines, '\n');
  }

  private static Set<String> keywords(String subject) {
    Set<String> words = new Set<String>();
    if (subject != null) {
      for (String w : subject.toLowerCase().split('[^\\p{L}\\p{N}]+')) {
        if (w.length() > 2 && !COMMON_WORDS.contains(w)) {
          words.add(w);
        }
      }
    }
    return words;
  }

  private static String describeAllowed() {
    List<String> queueNames = new List<String>();
    for (Group q : caseQueues().values()) {
      queueNames.add(q.Name);
    }
    return String.join(
      new List<String>{
        'Priority: ' + String.join(values(Case.Priority), ', '),
        'Type: ' + String.join(values(Case.Type), ', '),
        'Reason: ' + String.join(values(Case.Reason), ', '),
        'Queue: ' +
        (queueNames.isEmpty()
          ? 'none (no queue accepts cases)'
          : String.join(queueNames, ', '))
      },
      '\n'
    );
  }

  /** Active values of a picklist field. */
  public static List<String> values(Schema.SObjectField field) {
    List<String> names = new List<String>();
    for (Schema.PicklistEntry p : field.getDescribe().getPicklistValues()) {
      if (p.isActive()) {
        names.add(p.getValue());
      }
    }
    return names;
  }

  private static String orNone(String value) {
    return String.isBlank(value) ? 'not set' : value;
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    return 'Something went wrong. You may not have access to this data.';
  }
}
