/** Messages, limits and small text helpers shared by the Proactive_Service_Outreach actions. */
public with sharing class PO_Text {
  /** A problem that is safe to show to the user. */
  public class OutreachException extends Exception {
  }

  public static final String UNAVAILABLE = 'The service outreach data could not be read. Ask your Salesforce administrator to check that you have the Service Outreach Access permission set.';
  public static final String INCOMPLETE = 'This list may not be complete: it covers only records you can see that match the rules above.';
  private static final Integer MAX_PAGE = 999;

  /**
   * Writes a date and time in the user's time zone.
   * @param value The moment, or null
   * @return For example "5 Mar 2026, 14:30", or "not set"
   */
  public static String formatMoment(Datetime value) {
    return value == null ? 'not set' : value.format('d MMM yyyy, HH:mm');
  }

  /**
   * Puts text on one line and cuts it if it is too long.
   * @param value The text; null counts as blank
   * @param maxLength Longest text to return, 4 or more
   * @return The text on one line
   */
  public static String toLine(String value, Integer maxLength) {
    return (value ?? '').normalizeSpace().abbreviate(maxLength);
  }

  /**
   * Builds a LIKE pattern for a bind variable.
   * @param value Text to look for, taken literally
   * @return The pattern for "contains this text"
   */
  public static String toContainsPattern(String value) {
    return '%' +
      value.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_') +
      '%';
  }

  /**
   * Writes a number with its noun.
   * @param quantity The number
   * @param noun The noun for one
   * @return For example "1 customer" or "3 customers"
   */
  public static String count(Integer quantity, String noun) {
    return quantity + ' ' + noun + (quantity == 1 ? '' : 's');
  }

  /**
   * Reads a page number.
   * @param value Text from the user; anything that is not a positive number counts as 1
   * @return The page, 1 or more
   */
  public static Integer toPage(String value) {
    String digits = (value ?? '').trim();
    if (!digits.isNumeric() || digits.length() > 3) {
      return digits.isNumeric() ? MAX_PAGE : 1;
    }
    return Math.max(1, Integer.valueOf(digits));
  }

  /**
   * Counts the pages a list needs.
   * @param itemCount Items in the list
   * @param pageSize Items on a page
   * @return Number of pages, at least 1
   */
  public static Integer countPages(Integer itemCount, Integer pageSize) {
    return Math.max(1, (itemCount + pageSize - 1) / pageSize);
  }

  /**
   * Reads a record Id.
   * @param value Text that may be an Id
   * @param type The object the Id must belong to
   * @return The Id, or null if the text is not an Id of that object
   */
  public static Id toId(String value, SObjectType type) {
    String candidate = (value ?? '').trim();
    if (!Pattern.matches('[a-zA-Z0-9]{15}([a-zA-Z0-9]{3})?', candidate)) {
      return null;
    }
    try {
      Id recordId = Id.valueOf(candidate);
      return recordId.getSobjectType() == type ? recordId : null;
    } catch (Exception notAnId) {
      // Fifteen letters can be an ordinary word, so this is not an error.
      return null;
    }
  }
}
