/**
 * Backs find_related_cases. Target: "apex://SR_RelatedCases"
 * Lists other cases from the same customer, and closed cases with a similar
 * subject together with their last comment.
 */
public with sharing class SR_RelatedCases {
  private static final Set<String> COMMON_WORDS = new Set<String>{
    'about',
    'after',
    'cannot',
    'case',
    'customer',
    'does',
    'from',
    'have',
    'help',
    'issue',
    'needs',
    'please',
    'problem',
    'question',
    'request',
    'support',
    'that',
    'this',
    'when',
    'with',
    'working'
  };

  public class Request {
    @InvocableVariable(
      label='Case Reference'
      description='Case Id or case number'
      required=true
    )
    public String caseRef;
  }
  public class Result {
    // Blank, not null: the agent script checks for blank to spot a failed read.
    @InvocableVariable(
      label='Related Cases'
      description='Other cases from this customer and similar closed cases'
    )
    public String relatedCases = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the search worked'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the search failed'
    )
    public String errorMessage;
  }

  /**
   * Find other cases from the same customer and similar closed cases.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Find Related Cases'
    description='Find other cases from the same customer and similar closed cases'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      try {
        Id caseId = SR_CaseFinder.find(r.caseRef);
        Case c = [
          SELECT Subject, ContactId, AccountId
          FROM Case
          WHERE Id = :caseId
          WITH USER_MODE
        ];
        res.relatedCases =
          'OTHER CASES FROM THIS CUSTOMER:\n' +
          sameCustomer(c) +
          '\n\nCLOSED CASES WITH A SIMILAR SUBJECT:\n' +
          similarClosed(c);
        res.isSuccess = true;
      } catch (Exception e) {
        res.errorMessage = safeMessage(e);
      }
      out.add(res);
    }
    return out;
  }

  private static String sameCustomer(Case c) {
    if (c.ContactId == null && c.AccountId == null) {
      return '- the case has no contact or account';
    }
    // An empty Id must not match every case without a contact or account.
    Set<Id> contactIds = new Set<Id>{ c.ContactId };
    Set<Id> accountIds = new Set<Id>{ c.AccountId };
    contactIds.remove(null);
    accountIds.remove(null);
    List<String> lines = new List<String>();
    for (Case other : [
      SELECT CaseNumber, Subject, Status, Priority
      FROM Case
      WHERE
        Id != :c.Id
        AND (ContactId IN :contactIds
        OR AccountId IN :accountIds)
      WITH USER_MODE
      ORDER BY CreatedDate DESC
      LIMIT 5
    ]) {
      lines.add(
        '- ' +
          other.CaseNumber +
          ' — ' +
          other.Subject +
          ' [' +
          other.Status +
          ', ' +
          other.Priority +
          ']'
      );
    }
    return lines.isEmpty() ? '- none found' : String.join(lines, '\n');
  }

  private static String similarClosed(Case c) {
    List<String> patterns = new List<String>();
    String subject = c.Subject == null ? '' : c.Subject.toLowerCase();
    for (String word : subject.split('[^\\p{L}\\p{N}]+')) {
      if (word.length() > 3 && !COMMON_WORDS.contains(word)) {
        patterns.add('%' + word + '%');
      }
    }
    if (patterns.isEmpty()) {
      return '- none found';
    }
    List<String> lines = new List<String>();
    for (Case other : [
      SELECT
        CaseNumber,
        Subject,
        (
          SELECT CommentBody
          FROM CaseComments
          ORDER BY CreatedDate DESC, Id DESC
          LIMIT 1
        )
      FROM Case
      WHERE Id != :c.Id AND IsClosed = TRUE AND Subject LIKE :patterns
      WITH USER_MODE
      ORDER BY ClosedDate DESC
      LIMIT 5
    ]) {
      String lastComment = other.CaseComments.isEmpty()
        ? 'no comments'
        : 'last comment: ' + other.CaseComments[0].CommentBody.abbreviate(300);
      lines.add(
        '- ' + other.CaseNumber + ' — ' + other.Subject + ' | ' + lastComment
      );
    }
    return lines.isEmpty() ? '- none found' : String.join(lines, '\n');
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    if (e instanceof SR_CaseFinder.CaseException) {
      return e.getMessage();
    }
    return 'Something went wrong. You may not have access to this data.';
  }
}
