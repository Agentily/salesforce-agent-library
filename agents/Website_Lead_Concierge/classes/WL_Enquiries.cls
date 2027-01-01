/**
 * Finds the enquiry a meeting may be booked for. The booking key is random and
 * stays inside the agent, so a visitor cannot name someone else's lead.
 */
public with sharing class WL_Enquiries {
  private Map<String, WL_Enquiry__c> enquiriesByKey;
  private Set<String> usedKeys = new Set<String>();

  /**
   * Loads the enquiries for one batch.
   * @param bookingKeys Keys passed by the script
   */
  public WL_Enquiries(Set<String> bookingKeys) {
    enquiriesByKey = WL_SystemAccess.getEnquiriesByBookingKey(bookingKeys);
  }

  /**
   * Finds the enquiry for a booking key.
   * @param bookingKey Key passed by the script
   * @return The enquiry, which has no meeting yet
   * @throws WL_Rules.VisitorException when there is none, or it already has a meeting
   */
  public WL_Enquiry__c requireOpen(String bookingKey) {
    WL_Enquiry__c enquiry = enquiriesByKey.get(bookingKey);
    if (enquiry == null) {
      throw new WL_Rules.VisitorException(
        'Contact details are needed before a meeting can be booked.'
      );
    }
    if (enquiry.Event_Id__c != null || usedKeys.contains(bookingKey)) {
      throw new WL_Rules.VisitorException(
        'A meeting has already been booked in this conversation.'
      );
    }
    return enquiry;
  }

  /**
   * Stops a second meeting for the same enquiry in one batch.
   * @param bookingKey Key passed by the script
   */
  public void markUsed(String bookingKey) {
    usedKeys.add(bookingKey);
  }
}
