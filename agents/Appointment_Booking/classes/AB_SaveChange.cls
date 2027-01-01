/**
 * Backs Appointment_Booking action save_change: target "apex://AB_SaveChange".
 *
 * Locks the calendar and checks everything again before saving, so a time that
 * was taken since the customer saw it cannot be booked twice. No email or
 * invitation is sent.
 */
public without sharing class AB_SaveChange {
  /**
   * Book, move or cancel an appointment for the verified contact after they confirmed.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Save Appointment Change'
    description='Book, move or cancel an appointment for the verified contact after they confirmed'
  )
  public static List<AB_ChangeResult> execute(List<AB_ChangeRequest> requests) {
    List<AB_ChangeResult> out = new List<AB_ChangeResult>();
    // One at a time on purpose: each booking changes what is free for the next.
    for (AB_ChangeRequest r : requests) {
      out.add(save(r));
    }
    return out;
  }

  private static AB_ChangeResult save(AB_ChangeRequest r) {
    AB_ChangeResult res = new AB_ChangeResult();
    try {
      AB_Calendar cal = new AB_Calendar();
      cal.lock();
      AB_Calendar.Change c = cal.check(r);
      if (c.kind == 'find') {
        throw new AB_Calendar.SetupException('find cannot be saved.');
      }
      Event e = new Event(Id = c.current?.Id);
      if (c.kind == 'cancel') {
        // Kept as a record of the booking, but no longer blocks the time.
        e.AB_Status__c = AB_Calendar.CANCELLED;
        e.ShowAs = 'Free';
        e.Subject = ('Cancelled: ' + c.current.Subject).left(255);
      } else {
        e.StartDateTime = c.startAt;
        e.EndDateTime = c.endAt;
      }
      if (c.kind == 'book') {
        Contact who = [
          SELECT Name
          FROM Contact
          WHERE Id = :c.contactId
          WITH SYSTEM_MODE
        ];
        e.OwnerId = cal.ownerId;
        e.WhoId = c.contactId;
        e.Subject = (c.appointmentType + ': ' + who.Name).left(255);
        e.Description = 'Booked by the customer through the Appointment Booking agent.';
        e.ShowAs = 'Busy';
        e.AB_Status__c = AB_Calendar.BOOKED;
        e.AB_Type__c = c.appointmentType;
      }
      Database.DMLOptions options = new Database.DMLOptions();
      options.EmailHeader.triggerUserEmail = false;
      options.EmailHeader.triggerOtherEmail = false;
      e.setOptions(options);
      if (c.kind == 'book') {
        Database.insert(e, AccessLevel.SYSTEM_MODE);
      } else {
        Database.update(e, AccessLevel.SYSTEM_MODE);
      }
      res.message = c.summary;
      res.isSuccess = true;
    } catch (AB_Calendar.BookingException e) {
      res.message = e.getMessage();
    } catch (Exception e) {
      // Never show internal errors to a customer.
      System.debug(LoggingLevel.ERROR, 'AB_SaveChange: ' + e.getMessage());
      res.message = 'The change could not be saved. Please try again.';
    }
    return res;
  }
}
