/**
 * Reads the record Ids and text that the PR_ actions receive, and formats
 * record values for the brief.
 */
public with sharing class PR_TextUtil {
  private static final Integer MAX_VALUE_LENGTH = 300;
  private static final Set<SObjectType> SUPPORTED_TYPES = new Set<SObjectType>{
    Account.SObjectType,
    Contact.SObjectType,
    Lead.SObjectType
  };
  /** Words a model may send when it has no value. */
  private static final Set<String> BLANK_WORDS = new Set<String>{
    'none',
    'any',
    'null',
    'unknown',
    'n/a'
  };

  /**
   * Reads a record Id from text.
   * @param value Text that may be a record Id
   * @return The Id, if it is an account, contact or lead Id. Otherwise null
   */
  public static Id toRecordId(String value) {
    String candidate = toText(value);
    if (!Pattern.matches('[a-zA-Z0-9]{15}([a-zA-Z0-9]{3})?', candidate)) {
      return null;
    }
    try {
      Id recordId = Id.valueOf(candidate);
      return SUPPORTED_TYPES.contains(recordId.getSobjectType())
        ? recordId
        : null;
    } catch (Exception notAnId) {
      // A 15-letter word, or the Id of an object that does not exist here.
      return null;
    }
  }

  /**
   * Tidies text sent by the agent.
   * @param value Text from the agent
   * @return Trimmed text. Blank for null and for words that mean "no value"
   */
  public static String toText(String value) {
    String trimmed = (value ?? '').trim();
    return BLANK_WORDS.contains(trimmed.toLowerCase()) ? '' : trimmed;
  }

  /**
   * Tidies text that comes from a record.
   * @param value Text from a record
   * @return The text on one short line, so it cannot pass for part of the
   * layout of the brief
   */
  public static String toLine(String value) {
    return (value ?? '')
      .replaceAll('\\s+', ' ')
      .trim()
      .abbreviate(MAX_VALUE_LENGTH);
  }

  /**
   * Joins the parts of a line that have a value.
   * @param values Possible parts of a line
   * @return The parts that are not blank, separated by commas
   */
  public static String joinFilled(List<String> values) {
    List<String> filled = new List<String>();
    for (String value : values) {
      if (String.isNotBlank(value)) {
        filled.add(value);
      }
    }
    return String.join(filled, ', ');
  }

  /**
   * Formats a date as a day.
   * @param value A date, or null
   * @return The date as "5 Jan 2027", or "no date"
   */
  public static String toDay(Date value) {
    return format(value, 'd MMM yyyy');
  }

  /**
   * Formats a date as a month.
   * @param value A date, or null
   * @return The month as "January 2027", or "no date"
   */
  public static String toMonth(Date value) {
    return format(value, 'MMMM yyyy');
  }

  private static String format(Date value, String dateFormat) {
    return value == null
      ? 'no date'
      : Datetime.newInstance(value, Time.newInstance(12, 0, 0, 0))
          .format(dateFormat);
  }
}
