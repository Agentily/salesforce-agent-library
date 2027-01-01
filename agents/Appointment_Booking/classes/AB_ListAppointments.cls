/**
 * Backs Appointment_Booking action list_appointments: target "apex://AB_ListAppointments".
 * Returns only the verified contact's own upcoming appointments.
 */
public with sharing class AB_ListAppointments {
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified Contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
  }
  public class Result {
    @InvocableVariable(
      label='Appointments'
      description='Upcoming appointments, each with its start code'
    )
    public String appointmentsSummary = '';
    @InvocableVariable(
      label='Match Count'
      description='Number of upcoming appointments'
    )
    public String matchCount = '0';
    @InvocableVariable(
      label='Is Success'
      description='Whether the appointments could be read'
    )
    public Boolean isSuccess = false;
  }

  /**
   * List the upcoming appointments of the verified contact.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='List My Appointments'
    description='List the upcoming appointments of the verified contact'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      out.add(res);
      try {
        AB_Calendar cal = new AB_Calendar();
        List<String> lines = new List<String>();
        for (Event e : cal.upcoming(AB_Calendar.toContactId(r.contactId))) {
          lines.add(
            '- ' +
              cal.describe(e.AB_Type__c, e.StartDateTime, e.EndDateTime, null) +
              ' [start code ' +
              cal.code(e.StartDateTime) +
              ']'
          );
        }
        res.matchCount = String.valueOf(lines.size());
        res.appointmentsSummary = lines.isEmpty()
          ? 'No upcoming appointments.'
          : String.join(lines, '\n');
        res.isSuccess = true;
      } catch (Exception e) {
        // Never show internal errors to a customer.
        System.debug(
          LoggingLevel.ERROR,
          'AB_ListAppointments: ' + e.getMessage()
        );
        res.appointmentsSummary = 'The appointments could not be read right now.';
      }
    }
    return out;
  }
}
