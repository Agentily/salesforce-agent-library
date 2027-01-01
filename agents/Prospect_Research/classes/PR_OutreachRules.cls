/**
 * The rules every outreach draft must pass. PR_CheckDraft applies them before
 * the seller sees a draft, and PR_SaveDraft applies them again before saving.
 */
public with sharing class PR_OutreachRules {
  public static final Integer MAX_SUBJECT_LENGTH = 200;
  public static final Integer MAX_BODY_LENGTH = 2500;
  /** Shorter case subjects and deal names, such as "Question", are too common to match on. */
  private static final Integer MIN_NAME_LENGTH = 12;
  private static final Integer MAX_ROWS = 1000;
  private static final String SUBJECT_PREFIX = 'subject:';
  private static final Pattern PLACEHOLDER = Pattern.compile(
    '\\[[^\\]\\n]{1,80}\\]'
  );

  /** A refusal, with a message that is safe to show to the seller. */
  public class OutreachException extends Exception {
  }

  /** An email draft. */
  public class Draft {
    public String subject;
    public String body;
  }

  /**
   * Decides whether this person may be emailed.
   * @param person Person the email is for
   * @return Why no email may be written. Blank when it may
   */
  public static String getEmailBlock(PR_PersonSelector.Person person) {
    if (person.isEmailOptOut == null) {
      return 'The email opt-out setting for ' +
        person.name +
        ' could not be read with your access, so no email can be drafted or saved. Ask your admin for the Prospect Research Access permission set.';
    }
    return person.isEmailOptOut
      ? person.name +
        ' has opted out of email, so no email can be drafted or saved.'
      : '';
  }

  /**
   * Splits a written draft into subject and text.
   * @param draftText Written draft that starts with a "Subject:" line
   * @return The subject and the text. Both are null without a subject line
   */
  public static Draft parse(String draftText) {
    Draft parsed = new Draft();
    String text = (draftText ?? '').remove('\r').trim();
    String firstLine = text.substringBefore('\n').remove('*').trim();
    if (firstLine.toLowerCase().startsWith(SUBJECT_PREFIX)) {
      parsed.subject = firstLine.substring(SUBJECT_PREFIX.length()).trim();
      parsed.body = text.contains('\n') ? text.substringAfter('\n').trim() : '';
    }
    return parsed;
  }

  /** Open cases and deals that a draft must not mention. */
  public class InternalRecords {
    public List<Case> openCases = new List<Case>();
    public List<Opportunity> deals = new List<Opportunity>();
  }

  /**
   * Reads the cases and deals a draft must not mention.
   * @param people People the drafts are for
   * @return Open cases and deals of those people and their accounts, as far as
   * the user may see them. What the user cannot see, the agent never showed
   */
  public static InternalRecords getInternalRecords(
    List<PR_PersonSelector.Person> people
  ) {
    Set<Id> accountIds = new Set<Id>();
    Set<Id> contactIds = new Set<Id>();
    for (PR_PersonSelector.Person person : people) {
      if (person.kind == 'contact') {
        contactIds.add(person.recordId);
        accountIds.add(person.accountId);
      }
    }
    accountIds.remove(null);
    InternalRecords records = new InternalRecords();
    try {
      records.openCases = [
        SELECT CaseNumber, Subject, AccountId, ContactId
        FROM Case
        WHERE
          IsClosed = FALSE
          AND (AccountId IN :accountIds
          OR ContactId IN :contactIds)
        WITH USER_MODE
        ORDER BY CreatedDate DESC
        LIMIT :MAX_ROWS
      ];
    } catch (QueryException noAccess) {
      records.openCases = new List<Case>();
    }
    try {
      records.deals = [
        SELECT Name, AccountId
        FROM Opportunity
        WHERE AccountId IN :accountIds
        WITH USER_MODE
        ORDER BY CloseDate DESC
        LIMIT :MAX_ROWS
      ];
    } catch (QueryException noAccess) {
      records.deals = new List<Opportunity>();
    }
    return records;
  }

  /**
   * Checks a draft and returns normally only if it may be shown and saved.
   * @param person Person the draft is for. Null when not found
   * @param draft The draft
   * @param internalRecords Records from getInternalRecords
   * @throws OutreachException With the reason for the seller
   */
  public static void validate(
    PR_PersonSelector.Person person,
    Draft draft,
    InternalRecords internalRecords
  ) {
    if (person == null) {
      throw new OutreachException(
        'That contact or lead was not found among the records you can see.'
      );
    }
    String emailBlock = getEmailBlock(person);
    if (String.isNotBlank(emailBlock)) {
      throw new OutreachException(emailBlock);
    }
    if (String.isBlank(draft.subject) || String.isBlank(draft.body)) {
      throw new OutreachException('The draft has no subject or no text.');
    }
    if (
      draft.subject.length() > MAX_SUBJECT_LENGTH ||
      draft.body.length() > MAX_BODY_LENGTH
    ) {
      throw new OutreachException(
        'The draft is too long for a first outreach email.'
      );
    }
    String fullText = draft.subject + '\n' + draft.body;
    if (PLACEHOLDER.matcher(fullText).find()) {
      throw new OutreachException(
        'The draft still has text in square brackets that must be filled in.'
      );
    }
    validateNoInternalNames(person, fullText, internalRecords);
  }

  private static void validateNoInternalNames(
    PR_PersonSelector.Person person,
    String fullText,
    InternalRecords internalRecords
  ) {
    for (Case openCase : internalRecords.openCases) {
      Boolean isRelated =
        openCase.ContactId == person.recordId ||
        isSameAccount(openCase.AccountId, person);
      if (
        isRelated &&
        (fullText.contains(openCase.CaseNumber) ||
        isNamed(openCase.Subject, fullText))
      ) {
        throw new OutreachException(
          'The draft mentions an open support case. Leave support cases out of a first outreach email.'
        );
      }
    }
    for (Opportunity deal : internalRecords.deals) {
      if (
        isSameAccount(deal.AccountId, person) && isNamed(deal.Name, fullText)
      ) {
        throw new OutreachException(
          'The draft contains the name of a deal in Salesforce. Deal names are internal, so describe the topic in other words.'
        );
      }
    }
  }

  private static Boolean isSameAccount(
    Id accountId,
    PR_PersonSelector.Person person
  ) {
    return accountId != null && accountId == person.accountId;
  }

  private static Boolean isNamed(String recordName, String fullText) {
    String name = (recordName ?? '').trim();
    return name.length() >= MIN_NAME_LENGTH &&
      fullText.containsIgnoreCase(name);
  }
}
