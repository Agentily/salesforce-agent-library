/**
 * Checks a status change, a note or a review flag, and writes the text the user
 * must agree to. Saves nothing.
 */
public with sharing class CH_UpdateChecker {
  private static final Integer MAX_NOTE = 2000;

  /** What the user asked to change. */
  public class Order {
    public String complaintRef;
    public String newStatus;
    public String note;
    public String flagForReview;
  }

  /** The checked change, or why it can't be made. */
  public class Proposal {
    public CH_Complaint__c record;
    public String newStatus = '';
    public String note = '';
    public Boolean isFlag = false;
    public String summary = '';
    public String errorMessage = '';
  }

  /**
   * Checks changes.
   * @param orders The changes to check
   * @return One proposal for each, in the same order
   */
  public static List<Proposal> check(List<Order> orders) {
    List<String> references = new List<String>();
    for (Order item : orders) {
      references.add(item.complaintRef);
    }
    List<CH_ComplaintFinder.Match> matches = CH_ComplaintFinder.find(
      references
    );
    Set<String> todaysNotes = loadTodaysNotes(matches);
    List<Proposal> proposals = new List<Proposal>();
    for (Integer i = 0; i < orders.size(); i++) {
      proposals.add(build(orders[i], matches[i], todaysNotes));
    }
    return proposals;
  }

  private static Proposal build(
    Order item,
    CH_ComplaintFinder.Match match,
    Set<String> todaysNotes
  ) {
    Proposal result = new Proposal();
    result.record = match.record;
    result.errorMessage = match.errorMessage;
    if (match.record == null) {
      return result;
    }
    String status = CH_TextRules.clean(item.newStatus);
    result.note = CH_TextRules.cleanText(item.note);
    result.isFlag = CH_TextRules.isYes(item.flagForReview);
    result.newStatus = status == ''
      ? ''
      : CH_ComplaintChecker.findChoice(CH_Complaint__c.Status__c, status);
    if (status == '' && result.note == '' && !result.isFlag) {
      result.errorMessage = 'What should change? I can set a status, add a note, or flag the complaint for a person to review.';
    } else if (result.newStatus == null) {
      result.errorMessage =
        'That is not a status. Choose from: ' +
        String.join(
          CH_ComplaintChecker.getChoices(CH_Complaint__c.Status__c),
          ', '
        ) +
        '. The decision, such as upheld, is recorded by a person on the complaint.';
    } else if (result.newStatus != '') {
      result.errorMessage = findStatusProblem(match.record, result.newStatus);
    }
    if (
      result.errorMessage == '' && result.note.contains(CH_DraftWriter.LABEL)
    ) {
      result.errorMessage = 'That text is a draft, not a note. Ask me for the draft again, and I will offer to save it as a draft.';
    }
    if (result.errorMessage == '') {
      result.errorMessage = CH_TextRules.findProblem(
        result.note,
        'The note',
        MAX_NOTE
      );
    }
    if (result.errorMessage == '') {
      result.errorMessage = findRepeat(result, todaysNotes);
    }
    if (result.errorMessage == '') {
      result.summary = summarize(result);
    }
    return result;
  }

  private static String findStatusProblem(
    CH_Complaint__c record,
    String newStatus
  ) {
    if (record.Status__c == newStatus) {
      return record.Name + ' already has the status ' + newStatus + '.';
    }
    if (record.Status__c == CH_ComplaintFinder.CLOSED) {
      return record.Name +
        ' is closed. Only a person can reopen it, on the complaint record.';
    }
    return newStatus == CH_ComplaintFinder.CLOSED &&
      record.Final_Response_Sent_Date__c == null
      ? record.Name +
        ' can\'t be closed yet, because no final response is recorded as sent. The person who sent it must fill in Final Response Sent Date on the complaint record. I can\'t do that.'
      : '';
  }

  private static String findRepeat(Proposal item, Set<String> todaysNotes) {
    if (item.isFlag && item.record.Needs_Person_Review__c) {
      return item.record.Name +
        ' is already flagged for a person to review. ' +
        getReviewContact();
    }
    return item.note != '' && todaysNotes.contains(toNoteKey(item))
      ? 'The same note was already added to ' + item.record.Name + ' today.'
      : '';
  }

  private static String summarize(Proposal item) {
    List<String> lines = new List<String>{
      'Complaint: ' + CH_ComplaintFinder.describe(item.record)
    };
    if (item.newStatus != '') {
      lines.add(
        'Status: from ' + item.record.Status__c + ' to ' + item.newStatus
      );
    }
    if (item.newStatus == CH_ComplaintFinder.CLOSED) {
      lines.add(
        'Final response: recorded as sent on ' +
        CH_TextRules.formatDay(item.record.Final_Response_Sent_Date__c)
      );
      lines.add(
        'Decision, recorded by a person: ' +
        (item.record.Decision__c ?? 'not recorded')
      );
    }
    if (item.note != '') {
      lines.add('Note to add: ' + item.note);
    }
    if (item.isFlag) {
      lines.add(
        'Flag for a person to review soon: Yes. No reason is saved, and no alert is sent.'
      );
    }
    return String.join(lines, '\n');
  }

  /**
   * Says who to tell about a flagged complaint.
   * @return One sentence
   */
  public static String getReviewContact() {
    String contact = CH_Deadlines.getSetting().Review_Contact__c;
    return 'The flag sends no alert, so please tell ' +
      (String.isBlank(contact) ? 'your team lead' : contact) +
      ' yourself.';
  }

  /**
   * Makes a key for a note, to find the same note again.
   * @param item A checked change
   * @return The complaint and the note
   */
  public static String toNoteKey(Proposal item) {
    return item.record.Id + '|' + item.note;
  }

  private static Set<String> loadTodaysNotes(
    List<CH_ComplaintFinder.Match> matches
  ) {
    Set<Id> complaintIds = new Set<Id>();
    for (CH_ComplaintFinder.Match match : matches) {
      if (match.record != null) {
        complaintIds.add(match.record.Id);
      }
    }
    Set<String> keys = new Set<String>();
    if (complaintIds.isEmpty()) {
      return keys;
    }
    for (CH_Complaint_Entry__c entry : [
      SELECT Complaint__c, Details__c
      FROM CH_Complaint_Entry__c
      WHERE
        Complaint__c IN :complaintIds
        AND Type__c = 'Note'
        AND CreatedDate = TODAY
      WITH USER_MODE
      ORDER BY CreatedDate DESC
      LIMIT 2000
    ]) {
      keys.add(
        entry.Complaint__c + '|' + CH_TextRules.cleanText(entry.Details__c)
      );
    }
    return keys;
  }
}
