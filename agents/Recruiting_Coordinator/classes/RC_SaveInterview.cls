/**
 * Backs Recruiting_Coordinator action save_interview: target "apex://RC_SaveInterview".
 * Saves the change to an interview that the user confirmed. Locks the interviewer and
 * the application, checks everything again, and saves only if the result is still exactly
 * what the user agreed to. Sends no invitation and no message.
 */
public with sharing class RC_SaveInterview {
  private static final String NOT_SAVED = 'Nothing was changed. ';
  private static final String EVENT_SUBJECT = 'Interview: ';
  private static final String CANCELLED_PREFIX = 'CANCELLED ';

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Change Type'
      description='schedule, move or cancel'
      required=true
    )
    public String changeType;
    @InvocableVariable(
      label='Reference'
      description='For schedule: the application. For move or cancel: the interview.'
      required=true
    )
    public String reference;
    @InvocableVariable(
      label='Interviewer'
      description='Who holds a new interview'
    )
    public String interviewer;
    @InvocableVariable(
      label='Day'
      description='Day of the interview, yyyy-MM-dd'
    )
    public String day;
    @InvocableVariable(label='Start Time' description='Start time, HH:mm')
    public String startTime;
    @InvocableVariable(
      label='Minutes'
      description='Length in minutes, or blank for the default or current length'
    )
    public String minutes;
    @InvocableVariable(label='Format' description='Phone, Video or On site')
    public String format;
    @InvocableVariable(
      label='Time Zone'
      description='Time zone of the day and time, or blank'
    )
    public String timeZone;
    @InvocableVariable(
      label='Confirmed Summary'
      description='The exact text the user agreed to, from RC_CheckInterview'
      required=true
    )
    public String confirmedSummary;
  }

  /** The answer to one request. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What happened, to repeat to the user'
    )
    public String message = '';
    @InvocableVariable(label='Interview Id' description='The interview')
    public String interviewId = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the change was saved'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why nothing was saved'
    )
    public String errorMessage = '';
  }

  /**
   * Saves confirmed changes to interviews.
   * @param requests The changes the user confirmed
   * @return One result for each request
   */
  @InvocableMethod(
    label='RC Save Interview'
    description='Schedule, move or cancel the interview the user confirmed. Sends nothing.'
  )
  public static List<Result> execute(List<Request> requests) {
    Savepoint beforeSave = Database.setSavepoint();
    try {
      return saveAll(requests);
    } catch (RC_Rules.RecruitingException setupProblem) {
      Database.rollback(beforeSave);
      return refuseAll(requests, setupProblem.getMessage());
    } catch (QueryException noAccess) {
      Database.rollback(beforeSave);
      return refuseAll(requests, RC_Rules.UNAVAILABLE);
    } catch (Exception failure) {
      // Missing access to an object is a TypeException, a refused record a DmlException.
      Database.rollback(beforeSave);
      return refuseAll(
        requests,
        'Salesforce did not accept the change. Ask your administrator to check your access to interviews and to the calendar of the interviewer.'
      );
    }
  }

  private static List<Result> saveAll(List<Request> requests) {
    List<RC_InterviewPlanner.Order> orders = toOrders(requests);
    Set<Id> lockedIds = new Set<Id>();
    for (
      RC_InterviewPlanner.Plan plan : RC_InterviewPlanner.check(orders, false)
    ) {
      if (plan.errorMessage == '') {
        lockedIds.add(plan.application.Id);
        lockedIds.add(plan.interviewerId);
      }
    }
    lockedIds.remove(null);
    // Locked first, so that the second check sees every interview already saved.
    RC_SystemAccess.lock(lockedIds);
    List<RC_InterviewPlanner.Plan> plans = RC_InterviewPlanner.check(
      orders,
      true
    );
    List<Result> results = new List<Result>();
    List<RC_InterviewPlanner.Plan> accepted = new List<RC_InterviewPlanner.Plan>();
    List<Result> acceptedResults = new List<Result>();
    Set<Id> usedInterviewIds = new Set<Id>();
    for (Integer i = 0; i < plans.size(); i++) {
      Result result = new Result();
      results.add(result);
      if (plans[i].errorMessage != '') {
        result.errorMessage = NOT_SAVED + plans[i].errorMessage;
      } else if (plans[i].summary != requests[i].confirmedSummary) {
        result.errorMessage =
          NOT_SAVED +
          'Something has changed since you saw the details. Please ask again.';
      } else if (
        plans[i].interview != null &&
        !usedInterviewIds.add(plans[i].interview.Id)
      ) {
        result.errorMessage =
          NOT_SAVED + 'This interview is already being changed.';
      } else {
        accepted.add(plans[i]);
        acceptedResults.add(result);
      }
    }
    save(accepted, acceptedResults);
    return results;
  }

  private static void save(
    List<RC_InterviewPlanner.Plan> plans,
    List<Result> results
  ) {
    List<RC_Interview__c> interviews = new List<RC_Interview__c>();
    List<RC_Interview__c> existing = new List<RC_Interview__c>();
    for (RC_InterviewPlanner.Plan plan : plans) {
      interviews.add(toInterview(plan));
      if (plan.interview != null) {
        existing.add(plan.interview);
      }
    }
    Database.upsert(interviews, AccessLevel.USER_MODE);
    Map<Id, RC_Interview__c> savedById = new Map<Id, RC_Interview__c>(
      [
        SELECT Name
        FROM RC_Interview__c
        WHERE Id IN :interviews
        WITH USER_MODE
        LIMIT 10000
      ]
    );
    Map<Id, Event> eventsByInterview = RC_SystemAccess.getEventsByInterview(
      existing
    );
    List<Event> newEvents = new List<Event>();
    List<Event> changedEvents = new List<Event>();
    for (Integer i = 0; i < plans.size(); i++) {
      Id interviewId = interviews[i].Id;
      Event entry = eventsByInterview.get(interviewId);
      if (entry != null) {
        applyTo(entry, plans[i]);
        changedEvents.add(entry);
      } else if (plans[i].changeType != RC_InterviewPlanner.CANCEL) {
        newEvents.add(toEvent(plans[i], interviewId));
      }
      results[i].interviewId = interviewId;
      results[i].message = describe(plans[i], savedById.get(interviewId).Name);
      results[i].isSuccess = true;
    }
    RC_SystemAccess.updateEvents(changedEvents);
    Database.insert(newEvents, AccessLevel.USER_MODE);
    List<RC_Interview__c> links = new List<RC_Interview__c>();
    for (Event entry : newEvents) {
      links.add(new RC_Interview__c(Id = entry.WhatId, Event_Id__c = entry.Id));
    }
    Database.update(links, AccessLevel.USER_MODE);
  }

  private static RC_Interview__c toInterview(RC_InterviewPlanner.Plan plan) {
    if (plan.changeType == RC_InterviewPlanner.CANCEL) {
      return new RC_Interview__c(
        Id = plan.interview.Id,
        Status__c = RC_Rules.CANCELLED
      );
    }
    RC_Interview__c item = new RC_Interview__c(
      Start_Time__c = plan.startAt,
      End_Time__c = plan.getEnd(),
      Time_Zone__c = plan.zone.getID(),
      Format__c = plan.format
    );
    if (plan.interview == null) {
      item.Application__c = plan.application.Id;
      item.Interviewer__c = plan.interviewerId;
      item.Status__c = RC_Rules.SCHEDULED;
    } else {
      item.Id = plan.interview.Id;
    }
    return item;
  }

  // The candidate's name is left out, because calendars are often shared widely.
  private static Event toEvent(RC_InterviewPlanner.Plan plan, Id interviewId) {
    return new Event(
      OwnerId = plan.interviewerId,
      WhatId = interviewId,
      Subject = (EVENT_SUBJECT +
        plan.application.Job_Opening__r.Name +
        ' (' +
        plan.application.Name +
        ')')
        .left(255),
      Description = plan.format +
        ' interview. Arranged with the Recruiting Coordinator agent. No invitation was sent.',
      StartDateTime = plan.startAt,
      EndDateTime = plan.getEnd(),
      ShowAs = 'Busy'
    );
  }

  private static void applyTo(Event entry, RC_InterviewPlanner.Plan plan) {
    if (plan.changeType == RC_InterviewPlanner.CANCEL) {
      entry.Subject = (CANCELLED_PREFIX + entry.Subject).left(255);
      entry.ShowAs = 'Free';
    } else {
      entry.StartDateTime = plan.startAt;
      entry.EndDateTime = plan.getEnd();
    }
  }

  private static String describe(
    RC_InterviewPlanner.Plan plan,
    String interviewNumber
  ) {
    String who =
      plan.application.Candidate_Name__c +
      ' with ' +
      plan.interviewerName;
    if (plan.changeType == RC_InterviewPlanner.CANCEL) {
      return 'Interview ' +
        interviewNumber +
        ' (' +
        who +
        ') is cancelled. Nobody was told: tell the candidate and the interviewer yourself.';
    }
    return 'Interview ' +
      interviewNumber +
      ' (' +
      who +
      ') is ' +
      (plan.interview == null ? 'scheduled for ' : 'moved to ') +
      plan.getPeriod() +
      '. It is in the calendar of ' +
      plan.interviewerName +
      '. No invitation or message was sent: tell the candidate and the interviewer yourself.';
  }

  private static List<Result> refuseAll(List<Request> requests, String reason) {
    List<Result> results = new List<Result>();
    for (Integer i = 0; i < requests.size(); i++) {
      Result result = new Result();
      result.errorMessage = NOT_SAVED + reason;
      results.add(result);
    }
    return results;
  }

  /**
   * Turns requests into orders for the planner.
   * @param requests The changes asked for
   * @return One order for each request
   */
  private static List<RC_InterviewPlanner.Order> toOrders(
    List<Request> requests
  ) {
    List<RC_InterviewPlanner.Order> orders = new List<RC_InterviewPlanner.Order>();
    for (Request request : requests) {
      RC_InterviewPlanner.Order item = new RC_InterviewPlanner.Order();
      item.changeType = request.changeType;
      item.reference = request.reference;
      item.interviewer = request.interviewer;
      item.day = request.day;
      item.startTime = request.startTime;
      item.minutes = request.minutes;
      item.format = request.format;
      item.timeZone = request.timeZone;
      orders.add(item);
    }
    return orders;
  }
}
