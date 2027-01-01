/** Lead Id checks shared by the Lead_Nurturing actions. */
public with sharing class LN_LeadIds {
  /**
   * Reads a lead Id from text.
   * @param value Text that should hold a lead Id
   * @return The Id, or null when the text is not a lead Id
   */
  public static Id parse(String value) {
    String text = value?.trim();
    if (String.isBlank(text) || !(text instanceof Id)) {
      return null;
    }
    Id result = (Id) text;
    return result.getSobjectType() == Lead.SObjectType ? result : null;
  }

  /**
   * The answer when there is no such lead.
   * @param value The text the user or agent gave
   * @return Message that is safe to show
   */
  public static String notFound(String value) {
    return 'Lead not found: ' + value;
  }
}
