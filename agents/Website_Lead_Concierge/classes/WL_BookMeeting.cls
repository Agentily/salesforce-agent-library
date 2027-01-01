/**
 * Backs Website_Lead_Concierge action book_meeting: target "apex://WL_BookMeeting".
 * Locks the calendar and checks everything again, so a time that was taken since
 * the visitor saw it is not booked twice. No email or invitation is sent.
 */
public with sharing class WL_BookMeeting {
  private static final String CLOSED = 'Meetings cannot be booked online right now.';
  private static final String FAILED = 'The meeting could not be booked. Please try again later.';

  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Booking Key'
      description='Key from the saved enquiry, passed by the script'
    )
    public String bookingKey;
    @InvocableVariable(
      label='Start Code'
      description='Start time from the check, passed by the script'
    )
    public String startCode;
    @InvocableVariable(
      label='Time Zone'
      description='Visitor time zone, to describe the meeting. Blank uses the calendar time zone.'
    )
    public String timeZone;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='The booked meeting, to tell the visitor. Blank if it was not booked.'
    )
    public String message = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the meeting was booked'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the meeting was not booked. Safe to show the visitor.'
    )
    public String errorMessage = '';
  }

  /** Accepted meetings and the enquiries they belong to, in the same order. */
  private class Batch {
    private List<Event> meetings = new List<Event>();
    private List<WL_Enquiry__c> enquiries = new List<WL_Enquiry__c>();
  }

  /**
   * Books confirmed meetings.
   * @param requests Meetings the visitors confirmed
   * @return Whether each was booked
   */
  @InvocableMethod(
    label='Book Website Meeting'
    description='Book the meeting the visitor confirmed'
  )
  public static List<Result> execute(List<Request> requests) {
    Savepoint beforeSave = Database.setSavepoint();
    try {
      return bookAll(requests);
    } catch (WL_Rules.SetupException setupProblem) {
      WL_Rules.logProblem('WL_BookMeeting', setupProblem);
      return refuseAll(requests, CLOSED);
    } catch (Exception problem) {
      Database.rollback(beforeSave);
      WL_Rules.logProblem('WL_BookMeeting', problem);
      return refuseAll(requests, FAILED);
    }
  }

  private static List<Result> bookAll(List<Request> requests) {
    WL_Calendar calendar = new WL_Calendar();
    // Locked before anything is read, so the checks see every meeting already saved.
    WL_SystemAccess.lock(calendar.ownerId);
    Set<String> bookingKeys = new Set<String>();
    for (Request request : requests) {
      bookingKeys.add(request.bookingKey);
    }
    WL_Enquiries enquiries = new WL_Enquiries(bookingKeys);
    Integer meetingsLeft = WL_Rules.getMeetingsLeft();
    Batch accepted = new Batch();
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      results.add(result);
      try {
        if (accepted.meetings.size() >= meetingsLeft) {
          throw new WL_Rules.VisitorException(CLOSED);
        }
        WL_Enquiry__c enquiry = enquiries.requireOpen(request.bookingKey);
        TimeZone visitorZone = calendar.parseVisitorZone(request.timeZone);
        Datetime startAt = parseStartCode(request.startCode);
        String problem = calendar.findProblem(startAt);
        if (problem != null) {
          // Offer other times on the same day.
          throw new WL_Rules.VisitorException(
            problem + '\n' + calendar.listFreeNear(startAt, request.timeZone)
          );
        }
        Event meeting = buildMeeting(enquiry, calendar, startAt);
        calendar.addBusy(meeting);
        enquiries.markUsed(request.bookingKey);
        accepted.meetings.add(meeting);
        accepted.enquiries.add(enquiry);
        result.message = calendar.describe(startAt, visitorZone);
        result.isSuccess = true;
      } catch (WL_Rules.VisitorException refusal) {
        result.errorMessage = refusal.getMessage();
      }
    }
    save(accepted);
    return results;
  }

  private static void save(Batch accepted) {
    if (accepted.meetings.isEmpty()) {
      return;
    }
    WL_SystemAccess.insertMeetings(accepted.meetings);
    List<WL_Enquiry__c> changes = new List<WL_Enquiry__c>();
    for (Integer i = 0; i < accepted.meetings.size(); i++) {
      changes.add(
        new WL_Enquiry__c(
          Id = accepted.enquiries[i].Id,
          Event_Id__c = accepted.meetings[i].Id,
          Meeting_Booked_At__c = WL_Rules.getNow()
        )
      );
    }
    WL_SystemAccess.saveEnquiries(changes);
  }

  private static Event buildMeeting(
    WL_Enquiry__c enquiry,
    WL_Calendar calendar,
    Datetime startAt
  ) {
    // Without a usable lead, staff find the visitor's details on the enquiry.
    Boolean hasLead = enquiry.Lead__c != null && !enquiry.Lead__r.IsConverted;
    String visitor = hasLead
      ? enquiry.Lead__r.Name + ', ' + enquiry.Lead__r.Company
      : 'see enquiry ' + enquiry.Name;
    return new Event(
      OwnerId = calendar.ownerId,
      WhoId = hasLead ? enquiry.Lead__c : null,
      Subject = ('Website meeting: ' + visitor).left(255),
      Description = 'Booked by a website visitor through the Website Lead Concierge agent. The visitor and the email address were not verified. No invitation was sent. Enquiry: ' +
        enquiry.Name,
      StartDateTime = startAt,
      EndDateTime = startAt.addMinutes(calendar.slotMinutes),
      IsAllDayEvent = false,
      ShowAs = 'Busy'
    );
  }

  private static Datetime parseStartCode(String startCode) {
    if (!Pattern.matches('\\d{12,14}', startCode ?? '')) {
      throw new WL_Rules.VisitorException('Please choose a time first.');
    }
    return Datetime.newInstance(Long.valueOf(startCode));
  }

  private static List<Result> refuseAll(
    List<Request> requests,
    String errorMessage
  ) {
    List<Result> results = new List<Result>();
    for (Integer i = 0; i < requests.size(); i++) {
      Result result = new Result();
      result.errorMessage = errorMessage;
      results.add(result);
    }
    return results;
  }
}
