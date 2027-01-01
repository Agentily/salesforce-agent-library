/**
 * Checks a complaint before it is logged, works out its due dates, looks for
 * duplicates, and writes the text the user must agree to. Saves nothing.
 */
public with sharing class CH_ComplaintChecker {
  public static final Integer MAX_DAYS_BACK = 365;
  private static final Integer MAX_WHAT_HAPPENED = 3000;
  private static final Integer MAX_OUTCOME = 1000;
  private static final Integer MAX_RELATED = 5;
  private static final String NOT_STATED = 'Not stated';

  /** What the user told the agent. */
  public class Order {
    public String customerRef;
    public String caseRef;
    public String category;
    public String channel;
    public String receivedDate;
    public String whatHappened;
    public String desiredOutcome;
    public String needsReview;
  }

  /** The checked complaint, or why it can't be logged. */
  public class Proposal {
    public CH_Complaint__c record;
    public String customerId = '';
    public String summary = '';
    public String errorMessage = '';
  }

  /**
   * Checks complaints.
   * @param orders The complaints to check
   * @return One proposal for each, in the same order
   */
  public static List<Proposal> check(List<Order> orders) {
    List<String> customerRefs = new List<String>();
    List<String> caseRefs = new List<String>();
    for (Order item : orders) {
      customerRefs.add(item.customerRef);
      caseRefs.add(item.caseRef);
    }
    List<CH_CustomerFinder.Match> matches = CH_CustomerFinder.find(
      customerRefs,
      caseRefs
    );
    List<Proposal> proposals = new List<Proposal>();
    for (Integer i = 0; i < orders.size(); i++) {
      proposals.add(build(orders[i], matches[i]));
    }
    List<CH_Complaint__c> related = loadRelated(proposals);
    for (Integer i = 0; i < proposals.size(); i++) {
      if (proposals[i].errorMessage == '') {
        proposals[i].summary = summarize(
          proposals[i].record,
          matches[i],
          related
        );
      }
    }
    return proposals;
  }

  /**
   * Lists the values a picklist allows.
   * @param field The picklist field
   * @return The active labels, in order
   */
  public static List<String> getChoices(SObjectField field) {
    List<String> choices = new List<String>();
    for (PicklistEntry entry : field.getDescribe().getPicklistValues()) {
      if (entry.isActive()) {
        choices.add(entry.getValue());
      }
    }
    return choices;
  }

  /**
   * Finds the picklist value that a word means.
   * @param field The picklist field
   * @param wanted Text from the agent
   * @return The exact value, or null
   */
  public static String findChoice(SObjectField field, String wanted) {
    for (String choice : getChoices(field)) {
      if (choice.equalsIgnoreCase(CH_TextRules.clean(wanted))) {
        return choice;
      }
    }
    return null;
  }

  private static Proposal build(Order item, CH_CustomerFinder.Match match) {
    Proposal result = new Proposal();
    String category = findChoice(CH_Complaint__c.Category__c, item.category);
    String channel = findChoice(CH_Complaint__c.Channel__c, item.channel);
    Date received = CH_TextRules.toDate(item.receivedDate);
    String happened = CH_TextRules.cleanText(item.whatHappened);
    String outcome = CH_TextRules.cleanText(item.desiredOutcome);
    List<String> problems = new List<String>{
      match.errorMessage,
      happened == '' ? 'What happened, in the customer\'s words?' : '',
      category == null
        ? 'Which category? Choose from: ' +
          String.join(getChoices(CH_Complaint__c.Category__c), ', ') +
          '.'
        : '',
      channel == null
        ? 'How did the customer complain? Choose from: ' +
          String.join(getChoices(CH_Complaint__c.Channel__c), ', ') +
          '.'
        : '',
      findDateProblem(received),
      CH_TextRules.findProblem(happened, 'What happened', MAX_WHAT_HAPPENED),
      CH_TextRules.findProblem(outcome, 'The outcome wanted', MAX_OUTCOME)
    };
    for (String problem : problems) {
      if (problem != '') {
        result.errorMessage = problem;
        return result;
      }
    }
    CH_Deadlines.DueDates due = CH_Deadlines.getDueDates(received);
    result.customerId = match.getCustomerId();
    result.record = new CH_Complaint__c(
      Contact__c = match.person?.Id,
      Account__c = match.company?.Id ?? match.person?.AccountId,
      Case__c = match.relatedCase?.Id,
      Category__c = category,
      Channel__c = channel,
      Status__c = 'New',
      Received_Date__c = received,
      What_Happened__c = happened,
      Desired_Outcome__c = outcome == '' ? NOT_STATED : outcome,
      Needs_Person_Review__c = CH_TextRules.isYes(item.needsReview),
      Acknowledgement_Due_Date__c = due.acknowledgement,
      Final_Response_Due_Date__c = due.finalResponse,
      Sample_Deadlines__c = CH_Deadlines.getSetting().Is_Sample__c,
      Duplicate_Key__c = CH_TextRules.toKey(
        new List<String>{
          result.customerId,
          match.relatedCase?.Id,
          String.valueOf(received),
          happened.toLowerCase().normalizeSpace()
        }
      )
    );
    return result;
  }

  private static String findDateProblem(Date received) {
    if (received == null) {
      return 'On which day was the complaint received?';
    }
    if (received > Date.today()) {
      return 'The day received can\'t be in the future.';
    }
    return received.daysBetween(Date.today()) > MAX_DAYS_BACK
      ? 'The day received is more than a year ago. Check the date. A person can log an older complaint on a new Complaint record.'
      : '';
  }

  private static List<CH_Complaint__c> loadRelated(List<Proposal> proposals) {
    Set<Id> contactIds = new Set<Id>();
    Set<Id> accountIds = new Set<Id>();
    Set<Id> caseIds = new Set<Id>();
    for (Proposal item : proposals) {
      if (item.record != null) {
        contactIds.add(item.record.Contact__c);
        accountIds.add(item.record.Account__c);
        caseIds.add(item.record.Case__c);
      }
    }
    contactIds.remove(null);
    accountIds.remove(null);
    caseIds.remove(null);
    if (contactIds.isEmpty() && accountIds.isEmpty()) {
      return new List<CH_Complaint__c>();
    }
    return [
      SELECT
        Name,
        Contact__c,
        Account__c,
        Case__c,
        Category__c,
        Received_Date__c,
        Status__c
      FROM CH_Complaint__c
      WHERE
        Case__c IN :caseIds
        OR (Status__c != :CH_ComplaintFinder.CLOSED
        AND (Contact__c IN :contactIds
        OR Account__c IN :accountIds))
      WITH USER_MODE
      ORDER BY Received_Date__c DESC, Name DESC
      LIMIT 2000
    ];
  }

  // The same case, or an open complaint from the same customer. Another contact
  // of the same account is another customer.
  private static Boolean isRelated(
    CH_Complaint__c other,
    CH_Complaint__c mine
  ) {
    if (mine.Case__c != null && other.Case__c == mine.Case__c) {
      return true;
    }
    if (other.Status__c == CH_ComplaintFinder.CLOSED) {
      return false;
    }
    return mine.Contact__c != null &&
      other.Contact__c != null
      ? other.Contact__c == mine.Contact__c
      : mine.Account__c != null && other.Account__c == mine.Account__c;
  }

  private static String summarize(
    CH_Complaint__c record,
    CH_CustomerFinder.Match match,
    List<CH_Complaint__c> related
  ) {
    List<String> lines = new List<String>{
      'Customer: ' + match.getLabel(),
      'Case: ' + (match.relatedCase?.CaseNumber ?? 'none'),
      'Category: ' + record.Category__c,
      'Received: ' +
      CH_TextRules.formatDay(record.Received_Date__c) +
      ', channel ' +
      record.Channel__c,
      'What happened: ' + record.What_Happened__c,
      'Outcome wanted: ' + record.Desired_Outcome__c,
      'Flag for a person to review soon: ' +
      (record.Needs_Person_Review__c ? 'Yes' : 'No'),
      'Acknowledgement due: ' +
      CH_TextRules.formatDay(record.Acknowledgement_Due_Date__c),
      'Final response due: ' +
      CH_TextRules.formatDay(record.Final_Response_Due_Date__c),
      CH_Deadlines.describeSource()
    };
    List<String> others = new List<String>();
    for (CH_Complaint__c other : related) {
      if (isRelated(other, record) && others.size() < MAX_RELATED) {
        others.add(
          other.Name +
            ' (' +
            other.Category__c +
            ', received ' +
            CH_TextRules.formatDay(other.Received_Date__c) +
            ', status ' +
            other.Status__c +
            ')'
        );
      }
    }
    if (!others.isEmpty()) {
      lines.add(
        'POSSIBLE DUPLICATE. This customer or case already has: ' +
          String.join(others, '; ') +
          '. Logging this one creates a separate complaint.'
      );
    }
    return String.join(lines, '\n');
  }
}
