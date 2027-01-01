/**
 * Writes replies to questions from candidates, word for word from approved
 * answers and from the facts of a job opening. The model only chooses which.
 */
public with sharing class RC_ReplyWriter {
  private static final Integer MAX_ANSWERS = 60;
  private static final String SAMPLE_WARNING = '[SAMPLE WORDING, replace before use] ';
  private static final Map<String, SObjectField> FIELDS_BY_FACT = new Map<String, SObjectField>{
    'location' => RC_Job_Opening__c.Location__c,
    'work arrangement' => RC_Job_Opening__c.Work_Arrangement__c,
    'employment type' => RC_Job_Opening__c.Employment_Type__c
  };

  /** What goes in the reply. */
  public class Order {
    public String answerKeys;
    public String opening;
    public String facts;
  }

  /** A reply, or why there is none. */
  public class Reply {
    public String text = '';
    public String errorMessage = '';
  }

  @TestVisible
  private static List<RC_Answer__mdt> approvedAnswers {
    get {
      if (approvedAnswers == null) {
        approvedAnswers = RC_SystemAccess.getActiveAnswers(MAX_ANSWERS);
      }
      return approvedAnswers;
    }
    set;
  }

  /**
   * Gives the usable approved answers.
   * @return Answers that have a question and an answer, by lower-case key
   */
  public static Map<String, RC_Answer__mdt> getAnswers() {
    Map<String, RC_Answer__mdt> answersByKey = new Map<String, RC_Answer__mdt>();
    for (RC_Answer__mdt approved : approvedAnswers) {
      if (
        !String.isBlank(approved.Question__c) &&
        !String.isBlank(approved.Answer__c)
      ) {
        answersByKey.put(approved.DeveloperName.toLowerCase(), approved);
      }
    }
    return answersByKey;
  }

  /**
   * Writes replies.
   * @param orders The answers and facts to use
   * @return One reply for each order, in the same order
   */
  public static List<Reply> write(List<Order> orders) {
    List<String> openingNames = new List<String>();
    for (Order item : orders) {
      openingNames.add(item.opening);
    }
    List<RC_Finder.Match> openings = RC_Finder.findOpenings(openingNames);
    Map<String, RC_Answer__mdt> answersByKey = getAnswers();
    List<Reply> replies = new List<Reply>();
    for (Integer i = 0; i < orders.size(); i++) {
      Reply item = new Reply();
      try {
        item.text = compose(orders[i], openings[i], answersByKey);
      } catch (RC_Rules.RecruitingException refusal) {
        item.errorMessage = refusal.getMessage();
      }
      replies.add(item);
    }
    return replies;
  }

  private static String compose(
    Order wanted,
    RC_Finder.Match opening,
    Map<String, RC_Answer__mdt> answersByKey
  ) {
    List<String> paragraphs = new List<String>();
    for (String key : splitList(wanted.answerKeys)) {
      RC_Answer__mdt approved = answersByKey.get(key);
      if (approved == null) {
        throw new RC_Rules.RecruitingException(
          'There is no approved answer to that question.'
        );
      }
      paragraphs.add(
        (approved.Is_Sample__c ? SAMPLE_WARNING : '') +
        approved.Answer__c.trim()
      );
    }
    Set<String> facts = splitList(wanted.facts);
    if (!facts.isEmpty()) {
      if (opening.record == null) {
        throw new RC_Rules.RecruitingException(opening.errorMessage);
      }
      paragraphs.add(describeFacts((RC_Job_Opening__c) opening.record, facts));
    }
    if (paragraphs.isEmpty()) {
      throw new RC_Rules.RecruitingException(
        'There is no approved answer to that question.'
      );
    }
    return 'Hello,\n\nThank you for your question.\n\n' +
      String.join(paragraphs, '\n\n') +
      '\n\nKind regards,\n' +
      RC_DraftWriter.getSender();
  }

  private static String describeFacts(
    RC_Job_Opening__c opening,
    Set<String> facts
  ) {
    List<String> lines = new List<String>{
      opening.Name.normalizeSpace() + ':'
    };
    for (String fact : facts) {
      String value;
      if (fact == 'closing date') {
        value = opening.Closing_Date__c == null
          ? null
          : RC_Clock.formatDate(opening.Closing_Date__c);
      } else if (fact == 'status') {
        value = opening.Status__c;
      } else if (FIELDS_BY_FACT.containsKey(fact)) {
        value = (String) opening.get(FIELDS_BY_FACT.get(fact));
      } else {
        throw new RC_Rules.RecruitingException(
          'The facts you can give are: status, location, work arrangement, employment type and closing date.'
        );
      }
      if (String.isBlank(value)) {
        throw new RC_Rules.RecruitingException(
          'The ' + fact + ' of ' + opening.Name + ' is not recorded.'
        );
      }
      lines.add('- ' + fact.capitalize() + ': ' + value.normalizeSpace());
    }
    return String.join(lines, '\n');
  }

  private static Set<String> splitList(String value) {
    Set<String> parts = new Set<String>();
    for (String part : RC_Rules.tidy(value).toLowerCase().split(',')) {
      String cleaned = RC_Rules.tidy(part).remove('[').remove(']');
      if (cleaned != '') {
        parts.add(cleaned);
      }
    }
    return parts;
  }
}
