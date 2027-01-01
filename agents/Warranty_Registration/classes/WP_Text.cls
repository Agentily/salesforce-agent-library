/** Small helpers and the customer messages shared by the Warranty_Registration actions. */
public with sharing class WP_Text {
  public static final String TRY_LATER = 'This could not be done right now.';
  public static final String NO_CUSTOMER = 'Your customer record could not be found.';

  /**
   * Reads a record Id safely.
   * @param raw Text that should be an Id
   * @param expectedType The object it must belong to
   * @return The Id, or null if the text is not an Id of that object
   */
  public static Id toId(String raw, SObjectType expectedType) {
    if (String.isBlank(raw) || !(raw.trim() instanceof Id)) {
      return null;
    }
    Id recordId = (Id) raw.trim();
    return recordId.getSobjectType() == expectedType ? recordId : null;
  }

  /**
   * Words a date for customers, with the month as a word so it can't be misread.
   * @param day The date
   * @return Text such as 5 Jan 2026
   */
  public static String formatDate(Date day) {
    return DateTime.newInstance(day, Time.newInstance(12, 0, 0, 0))
      .format('d MMM yyyy');
  }
}
