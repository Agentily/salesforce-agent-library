/**
 * Backs Appointment_Booking action check_change: target "apex://AB_CheckChange".
 * Checks a booking, move or cancellation and describes it. Saves nothing.
 */
public with sharing class AB_CheckChange {
  /**
   * Check a booking, move or cancellation for the verified contact without saving it.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Check Appointment Change'
    description='Check a booking, move or cancellation for the verified contact without saving it'
  )
  public static List<AB_ChangeResult> execute(List<AB_ChangeRequest> requests) {
    List<AB_ChangeResult> out = new List<AB_ChangeResult>();
    for (AB_ChangeRequest r : requests) {
      AB_ChangeResult res = new AB_ChangeResult();
      out.add(res);
      try {
        res.message = new AB_Calendar().check(r).summary;
        res.isSuccess = true;
      } catch (AB_Calendar.BookingException e) {
        res.message = e.getMessage();
      } catch (Exception e) {
        // Never show internal errors to a customer.
        System.debug(LoggingLevel.ERROR, 'AB_CheckChange: ' + e.getMessage());
        res.message = 'Online booking is not available right now.';
      }
    }
    return out;
  }
}
