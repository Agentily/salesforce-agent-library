/**
 * Writes acknowledgement and response drafts from fixed wording and the facts on
 * the complaint. It admits nothing and promises nothing. A decision is included
 * only as the user gave it, and only if the user says it is already approved.
 * Ask your legal or compliance team to check the wording.
 */
public with sharing class CH_DraftWriter {
  public static final String ACKNOWLEDGEMENT = 'Draft Acknowledgement';
  public static final String RESPONSE = 'Draft Response';
  private static final Integer MAX_DECISION = 2000;
  public static final String LABEL = 'DRAFT, NOT SENT. NEEDS HUMAN REVIEW before anyone uses it.';

  /** What the user asked for. */
  public class Order {
    public String complaintRef;
    public String kind;
    public String decision;
    public String isDecisionApproved;
  }

  /** The draft, or why there is none. */
  public class Draft {
    public CH_Complaint__c record;
    public String entryType = '';
    public String decision = '';
    public String text = '';
    public String errorMessage = '';
  }

  /**
   * Writes drafts.
   * @param orders The drafts to write
   * @return One draft for each, in the same order
   */
  public static List<Draft> write(List<Order> orders) {
    List<String> references = new List<String>();
    for (Order item : orders) {
      references.add(item.complaintRef);
    }
    List<CH_ComplaintFinder.Match> matches = CH_ComplaintFinder.find(
      references
    );
    List<Draft> drafts = new List<Draft>();
    for (Integer i = 0; i < orders.size(); i++) {
      drafts.add(build(orders[i], matches[i]));
    }
    return drafts;
  }

  private static Draft build(Order item, CH_ComplaintFinder.Match match) {
    Draft result = new Draft();
    result.record = match.record;
    result.errorMessage = match.errorMessage;
    if (match.record == null) {
      return result;
    }
    String kind = CH_TextRules.clean(item.kind).toLowerCase();
    result.entryType = kind == 'acknowledgement'
      ? ACKNOWLEDGEMENT
      : kind == 'response' ? RESPONSE : '';
    // An acknowledgement only confirms receipt, so a decision is left out of it.
    result.decision = result.entryType == ACKNOWLEDGEMENT
      ? ''
      : CH_TextRules.cleanText(item.decision);
    result.errorMessage = findProblem(
      result,
      CH_TextRules.isYes(item.isDecisionApproved)
    );
    if (result.errorMessage == '') {
      result.text = result.entryType == ACKNOWLEDGEMENT
        ? writeAcknowledgement(match.record)
        : writeResponse(match.record, result.decision);
    }
    return result;
  }

  private static String findProblem(Draft item, Boolean isApproved) {
    if (item.entryType == '') {
      return 'Which draft do you need: an acknowledgement or a response?';
    }
    if (
      item.record.Status__c == CH_ComplaintFinder.CLOSED ||
      item.record.Final_Response_Sent_Date__c != null
    ) {
      return item.record.Name +
        ' already has a final response recorded as sent, so no new draft was written.';
    }
    if (
      item.entryType == ACKNOWLEDGEMENT &&
      item.record.Acknowledgement_Sent_Date__c != null
    ) {
      return item.record.Name +
        ' already has an acknowledgement recorded as sent. Do you need a response draft instead?';
    }
    if (item.decision != '' && !isApproved) {
      return 'A response can only contain a decision or an offer that has already been approved. Has it been approved by someone who may decide this? If not, I can write the draft with a gap for the decision.';
    }
    return CH_TextRules.findProblem(
      item.decision,
      'The decision',
      MAX_DECISION
    );
  }

  private static String writeAcknowledgement(CH_Complaint__c record) {
    return String.join(
      new List<String>{
        writeOpening(record),
        'Thank you for contacting us. This is to confirm that we received your complaint on ' +
        CH_TextRules.formatDay(record.Received_Date__c) +
        '. Your reference is ' +
        record.Name +
        '.',
        writeFacts(record),
        'If anything above is not right, please tell us.',
        '[Reviewer: say when the customer can expect a reply, using your company\'s own rules.]',
        writeClosing()
      },
      '\n\n'
    );
  }

  private static String writeResponse(CH_Complaint__c record, String decision) {
    return String.join(
      new List<String>{
        writeOpening(record),
        'We are writing about your complaint ' +
        record.Name +
        ', which we received on ' +
        CH_TextRules.formatDay(record.Received_Date__c) +
        '.',
        writeFacts(record),
        decision == ''
          ? '[Reviewer: add what you found and the approved decision. None was given for this draft.]'
          : 'Our decision:\n' + decision,
        '[Reviewer: check the decision, and add anything your company\'s rules require in a response.]',
        writeClosing()
      },
      '\n\n'
    );
  }

  private static String writeOpening(CH_Complaint__c record) {
    return LABEL + '\n\nDear ' + (record.Contact__r?.Name ?? 'customer') + ',';
  }

  private static String writeFacts(CH_Complaint__c record) {
    return 'What we recorded from you:\n' +
      CH_TextRules.cleanText(record.What_Happened__c) +
      '\n\nWhat you asked for:\n' +
      CH_TextRules.cleanText(record.Desired_Outcome__c);
  }

  private static String writeClosing() {
    return 'Kind regards,\n[Reviewer: your name and contact details]';
  }
}
