/**
 * Finds the complaint a user means, by number, record Id or customer name,
 * among the complaints that user can see. Never guesses between several.
 */
public with sharing class CH_ComplaintFinder {
  public static final String CLOSED = 'Closed';
  public static final String NOT_FOUND = 'No complaint with that number or customer was found among those you can see.';
  private static final Integer MAX_CHOICES = 5;
  private static final Integer MAX_MATCHES = 2000;
  private static final Integer MIN_LENGTH = 2;
  private static final Integer NUMBER_LENGTH = 5;
  private static final Pattern NUMBER_PATTERN = Pattern.compile(
    '(?i)#?(?:CMP[- ]?)?0*(\\d{1,10})'
  );

  /** The complaint found, or why there is none. */
  public class Match {
    public CH_Complaint__c record;
    public String errorMessage = '';
  }

  /**
   * Finds one complaint for each reference.
   * @param references Complaint numbers, record Ids or customer names
   * @return One match for each reference, in the same order
   */
  public static List<Match> find(List<String> references) {
    Set<Id> complaintIds = new Set<Id>();
    Set<String> numbers = new Set<String>();
    Set<String> patterns = new Set<String>();
    for (String reference : references) {
      String wanted = CH_TextRules.clean(reference);
      String complaintNumber = toNumber(wanted);
      if (isComplaintId(wanted)) {
        complaintIds.add((Id) wanted);
      } else if (complaintNumber != null) {
        numbers.add(complaintNumber);
      } else if (isName(wanted)) {
        patterns.add('%' + escapeWildcards(wanted) + '%');
      }
    }
    List<CH_Complaint__c> candidates = new List<CH_Complaint__c>();
    if (!complaintIds.isEmpty() || !numbers.isEmpty() || !patterns.isEmpty()) {
      candidates = [
        SELECT
          Id,
          Name,
          Account__c,
          Account__r.Name,
          Contact__c,
          Contact__r.Name,
          Case__c,
          Case__r.CaseNumber,
          Category__c,
          Channel__c,
          Status__c,
          Decision__c,
          What_Happened__c,
          Desired_Outcome__c,
          Received_Date__c,
          Acknowledgement_Due_Date__c,
          Final_Response_Due_Date__c,
          Acknowledgement_Sent_Date__c,
          Final_Response_Sent_Date__c,
          Needs_Person_Review__c,
          Sample_Deadlines__c,
          CreatedDate,
          CreatedBy.Name
        FROM CH_Complaint__c
        WHERE
          Id IN :complaintIds
          OR Name IN :numbers
          OR Contact__r.Name LIKE :patterns
          OR Account__r.Name LIKE :patterns
        WITH USER_MODE
        ORDER BY Received_Date__c DESC, Name DESC
        LIMIT :MAX_MATCHES
      ];
    }
    List<Match> matches = new List<Match>();
    for (String reference : references) {
      matches.add(choose(CH_TextRules.clean(reference), candidates));
    }
    return matches;
  }

  /**
   * Holds complaints until the transaction ends, so that two saves at the same
   * moment can't both pass the duplicate check. Changes no field.
   * @param references Complaint Ids returned by an earlier check
   * @return How many complaints are held
   */
  public static Integer lock(List<String> references) {
    Set<Id> complaintIds = new Set<Id>();
    for (String reference : references) {
      if (isComplaintId(CH_TextRules.clean(reference))) {
        complaintIds.add((Id) CH_TextRules.clean(reference));
      }
    }
    if (complaintIds.isEmpty()) {
      return 0;
    }
    List<CH_Complaint__c> locked = [
      SELECT Id
      FROM CH_Complaint__c
      WHERE Id IN :complaintIds
      WITH USER_MODE
      LIMIT :MAX_MATCHES
      FOR UPDATE
    ];
    return locked.size();
  }

  /**
   * Names the customer on a complaint.
   * @param record A complaint from find()
   * @return The contact with their account, or the account
   */
  public static String getCustomer(CH_Complaint__c record) {
    String company = record.Account__r?.Name;
    String person = record.Contact__r?.Name;
    if (person == null) {
      return company ?? 'customer not recorded';
    }
    return person + (company == null ? '' : ' (' + company + ')');
  }

  /**
   * Writes one complaint on one line.
   * @param record A complaint from find()
   * @return Number, customer, category, day received and status
   */
  public static String describe(CH_Complaint__c record) {
    return record.Name +
      ', ' +
      getCustomer(record) +
      ', ' +
      record.Category__c +
      ', received ' +
      CH_TextRules.formatDay(record.Received_Date__c) +
      ', status ' +
      record.Status__c;
  }

  private static Match choose(String wanted, List<CH_Complaint__c> candidates) {
    Match result = new Match();
    if (wanted.length() == 0) {
      result.errorMessage = 'Which complaint? Give its number, such as CMP-00001, or the customer\'s name.';
      return result;
    }
    String complaintNumber = toNumber(wanted);
    List<CH_Complaint__c> fitting = new List<CH_Complaint__c>();
    for (CH_Complaint__c candidate : candidates) {
      Boolean isMatch = isComplaintId(wanted)
        ? candidate.Id == (Id) wanted
        : complaintNumber != null
            ? candidate.Name == complaintNumber
            : isName(wanted) &&
              ((candidate.Contact__r?.Name ?? '').containsIgnoreCase(wanted) ||
              (candidate.Account__r?.Name ?? '').containsIgnoreCase(wanted));
      if (isMatch) {
        fitting.add(candidate);
      }
    }
    if (fitting.size() == 1) {
      result.record = fitting[0];
    } else {
      result.errorMessage = fitting.isEmpty()
        ? NOT_FOUND
        : describeChoices(fitting);
    }
    return result;
  }

  private static String describeChoices(List<CH_Complaint__c> fitting) {
    List<String> choices = new List<String>();
    for (Integer i = 0; i < Math.min(MAX_CHOICES, fitting.size()); i++) {
      choices.add(describe(fitting[i]));
    }
    return 'More than one complaint fits: ' +
      String.join(choices, '; ') +
      (fitting.size() > MAX_CHOICES ? '; and others' : '') +
      '. Which one? Give the complaint number.';
  }

  private static String toNumber(String wanted) {
    Matcher parts = NUMBER_PATTERN.matcher(wanted);
    return parts.matches()
      ? 'CMP-' + parts.group(1).leftPad(NUMBER_LENGTH, '0')
      : null;
  }

  private static Boolean isComplaintId(String value) {
    return value.startsWith(
        CH_Complaint__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
          .getKeyPrefix()
      ) && value instanceof Id;
  }

  // An Id of another kind of record is not a name to search for.
  private static Boolean isName(String value) {
    return value.length() >= MIN_LENGTH &&
      !(value instanceof Id && value.containsAny('0123456789'));
  }

  private static String escapeWildcards(String value) {
    return value.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_');
  }
}
