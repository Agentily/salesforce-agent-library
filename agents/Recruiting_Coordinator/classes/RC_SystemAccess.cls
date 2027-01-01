/**
 * The only elevated-access class of Recruiting_Coordinator.
 *
 * Why `without sharing` and SYSTEM_MODE: a recruiter usually can't open another
 * person's calendar or every interview, but double bookings must still be
 * prevented, and the event of an interview must follow when it is moved.
 * Callers must keep these promises:
 *  - calendars and other people's interviews are read as times only;
 *  - an event is changed only when it belongs to an interview that the user has
 *    just changed in user mode;
 *  - applications are first read in user mode, and only drafts on them are looked for.
 */
public without sharing class RC_SystemAccess {
  private static final Integer MAX_ROWS = 10000;

  /**
   * Makes other saves for the same interviewers and applications wait until this
   * transaction ends.
   * @param recordIds Interviewers and applications
   */
  public static void lock(Set<Id> recordIds) {
    // Always in the same order, so that two saves can't block each other.
    List<Id> orderedIds = new List<Id>(recordIds);
    orderedIds.sort();
    List<RC_Calendar_Lock__c> locks = new List<RC_Calendar_Lock__c>();
    for (Id recordId : orderedIds) {
      locks.add(new RC_Calendar_Lock__c(Lock_Key__c = recordId));
    }
    Database.upsert(
      locks,
      RC_Calendar_Lock__c.Lock_Key__c,
      AccessLevel.SYSTEM_MODE
    );
  }

  /**
   * Reads what blocks time in calendars, as times only.
   * @param ownerIds Calendar owners
   * @param fromAt Start of the period
   * @param toAt End of the period
   * @return Events with owner, start and end, and nothing about their content
   */
  public static List<Event> getBusyEvents(
    Set<Id> ownerIds,
    Datetime fromAt,
    Datetime toAt
  ) {
    // All-day events are stored as midnight GMT, so look one day wider for them.
    Date lastDay = toAt.dateGmt().addDays(1);
    Datetime firstMidnight = Datetime.newInstanceGmt(
      fromAt.dateGmt().addDays(-1),
      Time.newInstance(0, 0, 0, 0)
    );
    return [
      SELECT OwnerId, IsAllDayEvent, ActivityDate, StartDateTime, EndDateTime
      FROM Event
      WHERE
        OwnerId IN :ownerIds
        AND IsRecurrence = FALSE
        AND ShowAs != 'Free'
        AND ((IsAllDayEvent = FALSE
        AND StartDateTime < :toAt
        AND EndDateTime > :fromAt)
        OR (IsAllDayEvent = TRUE
        AND ActivityDate <= :lastDay
        AND EndDateTime >= :firstMidnight))
      WITH SYSTEM_MODE
      LIMIT :MAX_ROWS
    ];
  }

  /**
   * Reads scheduled interviews, as times only. Needed because a person may have
   * deleted or changed the calendar event.
   * @param interviewerIds Interviewers
   * @param fromAt Start of the period
   * @param toAt End of the period
   * @return Interviews with interviewer, start and end, and nothing about the candidate
   */
  public static List<RC_Interview__c> getBusyInterviews(
    Set<Id> interviewerIds,
    Datetime fromAt,
    Datetime toAt
  ) {
    return [
      SELECT Interviewer__c, Start_Time__c, End_Time__c
      FROM RC_Interview__c
      WHERE
        Interviewer__c IN :interviewerIds
        AND Status__c = :RC_Rules.SCHEDULED
        AND Start_Time__c < :toAt
        AND End_Time__c > :fromAt
      WITH SYSTEM_MODE
      LIMIT :MAX_ROWS
    ];
  }

  /**
   * Finds the calendar events of interviews.
   * @param interviews Interviews read in user mode, with Event_Id__c
   * @return Events by interview Id. Only events that are linked both ways.
   */
  public static Map<Id, Event> getEventsByInterview(
    List<RC_Interview__c> interviews
  ) {
    Map<Id, Id> eventIdByInterview = new Map<Id, Id>();
    for (RC_Interview__c item : interviews) {
      if (item.Event_Id__c instanceof Id) {
        eventIdByInterview.put(item.Id, (Id) item.Event_Id__c);
      }
    }
    Map<Id, Event> eventsByInterview = new Map<Id, Event>();
    for (Event entry : [
      SELECT WhatId, Subject, StartDateTime, EndDateTime
      FROM Event
      WHERE
        Id IN :eventIdByInterview.values()
        AND WhatId IN :eventIdByInterview.keySet()
      WITH SYSTEM_MODE
      LIMIT :MAX_ROWS
    ]) {
      if (eventIdByInterview.get(entry.WhatId) == entry.Id) {
        eventsByInterview.put(entry.WhatId, entry);
      }
    }
    return eventsByInterview;
  }

  /**
   * Changes the events of interviews without sending any email.
   * @param events Events from getEventsByInterview
   */
  public static void updateEvents(List<Event> events) {
    Database.DMLOptions options = new Database.DMLOptions();
    options.optAllOrNone = true;
    options.EmailHeader.triggerUserEmail = false;
    options.EmailHeader.triggerOtherEmail = false;
    Database.update(events, options, AccessLevel.SYSTEM_MODE);
  }

  /**
   * Finds drafts that still wait for review, whoever saved them.
   * @param applicationIds Applications the user can read
   * @param subjects Subjects of the drafts to look for
   * @return Subjects that an open task on those applications already has
   */
  public static Set<String> getOpenDraftSubjects(
    Set<Id> applicationIds,
    Set<String> subjects
  ) {
    Set<String> found = new Set<String>();
    for (Task draft : [
      SELECT Subject
      FROM Task
      WHERE
        WhatId IN :applicationIds
        AND Subject IN :subjects
        AND IsClosed = FALSE
      WITH SYSTEM_MODE
      LIMIT :MAX_ROWS
    ]) {
      found.add(draft.Subject);
    }
    return found;
  }

  /**
   * Reads approved answers with SOQL, because getAll() cuts long text at 255 characters.
   * @param maxRows Most answers to return
   * @return Active answers, ordered by label
   */
  public static List<RC_Answer__mdt> getActiveAnswers(Integer maxRows) {
    return [
      SELECT DeveloperName, Question__c, Answer__c, Is_Sample__c
      FROM RC_Answer__mdt
      WHERE Active__c = TRUE
      WITH SYSTEM_MODE
      ORDER BY MasterLabel
      LIMIT :maxRows
    ];
  }
}
