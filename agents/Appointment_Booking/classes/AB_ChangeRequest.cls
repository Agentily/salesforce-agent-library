/** Input shared by AB_CheckChange and AB_SaveChange, so both check the same details. */
public class AB_ChangeRequest {
  @InvocableVariable(
    label='Contact Id'
    description='Verified Contact Id from the session, never from the customer'
    required=true
  )
  public String contactId;
  @InvocableVariable(
    label='Change Type'
    description='book, move, cancel, or find to look at one appointment'
    required=true
  )
  public String changeType;
  @InvocableVariable(
    label='Current Start'
    description='Start of the existing appointment, yyyy-MM-dd HH:mm in the calendar time zone. Not used for book.'
  )
  public String currentStart;
  @InvocableVariable(
    label='New Date'
    description='New date, yyyy-MM-dd. Used for book and move.'
  )
  public String newDate;
  @InvocableVariable(
    label='New Time'
    description='New start time, HH:mm. Used for book and move.'
  )
  public String newTime;
  @InvocableVariable(
    label='Time Zone'
    description='Time zone of the new date and time, for example Europe/Paris. Blank uses the calendar time zone.'
  )
  public String timeZone;
  @InvocableVariable(
    label='Appointment Type'
    description='Appointment type. Used for book.'
  )
  public String appointmentType;
}
