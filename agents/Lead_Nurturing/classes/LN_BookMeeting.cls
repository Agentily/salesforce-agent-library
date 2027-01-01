/** Backs Lead_Nurturing action book_meeting: target "apex://LN_BookMeeting" */
public with sharing class LN_BookMeeting {
  public class Request {
    @InvocableVariable(
      label='Lead Id'
      description='Lead record Id'
      required=true
    )
    public String leadId;
    @InvocableVariable(
      label='Start Time'
      description='Confirmed start in the user time zone, yyyy-MM-dd HH:mm'
      required=true
    )
    public String startTime;
  }
  public class Result {
    @InvocableVariable(label='Event Id' description='Id of the created Event')
    public String eventId;
    @InvocableVariable(label='Confirmation' description='Booked date and time')
    public String confirmation;
    @InvocableVariable(
      label='Is Success'
      description='Whether the meeting was booked'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if booking failed'
    )
    public String errorMessage;
  }

  /**
   * Create a 30-minute calendar Event with the Lead. Does not email an invitation.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Book Meeting'
    description='Create a 30-minute calendar Event with the Lead. Does not email an invitation.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    List<Event> events = new List<Event>();
    List<Result> pending = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      res.isSuccess = false;
      out.add(res);
      Id leadId = LN_LeadIds.parse(r.leadId);
      if (leadId == null) {
        res.errorMessage = LN_LeadIds.notFound(r.leadId);
        continue;
      }
      Datetime startAt;
      try {
        String v = r.startTime.trim().replace('T', ' ');
        startAt = Datetime.valueOf(v.length() == 16 ? v + ':00' : v);
      } catch (Exception e) {
        res.errorMessage = 'Start time must look like 2027-03-15 14:00.';
        continue;
      }
      if (startAt <= System.now()) {
        res.errorMessage = 'The meeting time must be in the future.';
        continue;
      }
      events.add(
        new Event(
          WhoId = leadId,
          Subject = 'Meeting',
          StartDateTime = startAt,
          DurationInMinutes = 30
        )
      );
      res.confirmation =
        startAt.format('EEE d MMM yyyy, HH:mm') +
        ' (' +
        UserInfo.getTimeZone().getID() +
        ')';
      pending.add(res);
    }
    List<Database.SaveResult> saved = Database.insert(
      events,
      false,
      AccessLevel.USER_MODE
    );
    for (Integer i = 0; i < saved.size(); i++) {
      Result res = pending[i];
      res.isSuccess = saved[i].isSuccess();
      if (res.isSuccess) {
        res.eventId = saved[i].getId();
      } else {
        res.confirmation = null;
        res.errorMessage = saved[i].getErrors()[0].getMessage();
      }
    }
    return out;
  }
}
