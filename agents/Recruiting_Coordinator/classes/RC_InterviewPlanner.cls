/**
 * Checks an interview that is to be scheduled, moved or cancelled, and writes the
 * exact text the user confirms. Saves nothing. The save runs the same check again.
 */
public with sharing class RC_InterviewPlanner {
  public static final String SCHEDULE = 'schedule';
  public static final String MOVE = 'move';
  public static final String CANCEL = 'cancel';
  private static final Integer MAX_ROWS = 10000;

  /** What the user asked for. */
  public class Order {
    public String changeType;
    /** The application to schedule for, or the interview to move or cancel. */
    public String reference;
    public String interviewer;
    public String day;
    public String startTime;
    public String minutes;
    public String format;
    public String timeZone;
  }

  /** A checked change, or why it can't be made. */
  public class Plan {
    public String changeType;
    public RC_Application__c application;
    /** The interview to move or cancel. Null for a new one. */
    public RC_Interview__c interview;
    public Id interviewerId;
    public String interviewerName;
    public Datetime startAt;
    public Integer minutes;
    public String format;
    public TimeZone zone;
    public String summary = '';
    public String errorMessage = '';

    /**
     * Gives the end of the interview.
     * @return Start plus length
     */
    public Datetime getEnd() {
      return startAt.addMinutes(minutes);
    }

    /**
     * Writes when the interview is.
     * @return Date, times and time zone
     */
    public String getPeriod() {
      return RC_Rules.formatPeriod(startAt, getEnd(), zone.getID());
    }
  }

  private List<Order> orders;
  private List<RC_Finder.Match> applications;
  private List<RC_Finder.Match> interviews;
  private List<RC_Finder.Match> interviewers;
  private Map<Id, List<RC_Interview__c>> comingByApplication = new Map<Id, List<RC_Interview__c>>();
  private RC_Calendar calendar;
  private Boolean isSaving;

  private RC_InterviewPlanner(List<Order> orders, Boolean isSaving) {
    this.orders = orders;
    this.isSaving = isSaving;
  }

  /**
   * Checks changes.
   * @param orders The changes asked for
   * @param isSaving Whether the changes are saved together, so that two of them can't take the same time
   * @return One plan for each order, in the same order
   */
  public static List<Plan> check(List<Order> orders, Boolean isSaving) {
    return new RC_InterviewPlanner(orders, isSaving).checkAll();
  }

  private List<Plan> checkAll() {
    load();
    List<Plan> plans = new List<Plan>();
    for (Integer i = 0; i < orders.size(); i++) {
      Plan item = new Plan();
      try {
        fill(item, i);
      } catch (RC_Rules.RecruitingException refusal) {
        item.errorMessage = refusal.getMessage();
      }
      plans.add(item);
    }
    return plans;
  }

  private void load() {
    List<String> applicationRefs = new List<String>();
    List<String> interviewRefs = new List<String>();
    List<String> interviewerRefs = new List<String>();
    for (Order item : orders) {
      Boolean isNew = item.changeType == SCHEDULE;
      applicationRefs.add(isNew ? item.reference : null);
      interviewRefs.add(isNew ? null : item.reference);
      interviewerRefs.add(isNew ? item.interviewer : null);
    }
    applications = RC_Finder.findApplications(applicationRefs);
    interviews = RC_Finder.findInterviews(interviewRefs);
    interviewers = RC_Finder.findInterviewers(interviewerRefs);
    Set<Id> applicationIds = new Set<Id>();
    Set<Id> interviewerIds = new Set<Id>();
    for (Integer i = 0; i < orders.size(); i++) {
      if (applications[i].record != null) {
        applicationIds.add(applications[i].record.Id);
      }
      if (interviewers[i].record != null) {
        interviewerIds.add(interviewers[i].record.Id);
      }
      RC_Interview__c existing = (RC_Interview__c) interviews[i].record;
      if (existing != null) {
        applicationIds.add(existing.Application__c);
        interviewerIds.add(existing.Interviewer__c);
      }
    }
    interviewerIds.remove(null);
    calendar = new RC_Calendar(interviewerIds);
    loadComing(applicationIds);
  }

  private void loadComing(Set<Id> applicationIds) {
    for (Id applicationId : applicationIds) {
      comingByApplication.put(applicationId, new List<RC_Interview__c>());
    }
    if (applicationIds.isEmpty()) {
      return;
    }
    for (RC_Interview__c item : [
      SELECT Name, Application__c, Start_Time__c, End_Time__c
      FROM RC_Interview__c
      WHERE
        Application__c IN :applicationIds
        AND Status__c = :RC_Rules.SCHEDULED
        AND End_Time__c > :RC_Rules.getNow()
      WITH USER_MODE
      LIMIT :MAX_ROWS
    ]) {
      comingByApplication.get(item.Application__c).add(item);
    }
  }

  private void fill(Plan item, Integer position) {
    Order wanted = orders[position];
    item.changeType = wanted.changeType;
    if (wanted.changeType == SCHEDULE) {
      fillNew(item, wanted, position);
    } else if (wanted.changeType == MOVE || wanted.changeType == CANCEL) {
      fillExisting(item, wanted, position);
    } else {
      throw new RC_Rules.RecruitingException(
        'An interview can be scheduled, moved or cancelled.'
      );
    }
  }

  private void fillNew(Plan item, Order wanted, Integer position) {
    item.application = (RC_Application__c) require(applications[position]);
    requireOpen(
      item.application.Name,
      item.application.Stage__c,
      item.application.Job_Opening__r
    );
    User person = (User) require(interviewers[position]);
    item.interviewerId = person.Id;
    item.interviewerName = person.Name;
    item.minutes = RC_Calendar.parseLength(wanted.minutes);
    item.format = parseFormat(wanted.format);
    item.zone = RC_Calendar.parseZone(wanted.timeZone, RC_Rules.getZone());
    item.startAt = parseStart(wanted, item);
    requireFree(item, new Set<Id>());
    item.summary =
      'Schedule an interview' +
      '\nCandidate: ' +
      describeCandidate(item.application) +
      '\nInterviewer: ' +
      item.interviewerName +
      '\nWhen: ' +
      item.getPeriod() +
      describeOtherZone(item, person.TimeZoneSidKey) +
      '\nFormat: ' +
      item.format +
      '\nThis puts an event in the interviewer\'s calendar. Nobody is invited or told.';
  }

  private void fillExisting(Plan item, Order wanted, Integer position) {
    RC_Interview__c existing = (RC_Interview__c) require(interviews[position]);
    if (existing.Status__c != RC_Rules.SCHEDULED) {
      throw new RC_Rules.RecruitingException(
        existing.Name +
          ' is ' +
          existing.Status__c.toLowerCase() +
          ', so it can\'t be changed here.'
      );
    }
    if (
      existing.Start_Time__c == null ||
      existing.End_Time__c == null ||
      existing.Start_Time__c <= RC_Rules.getNow()
    ) {
      throw new RC_Rules.RecruitingException(
        existing.Name +
        ' has already started, or has no time. A person can correct it on the record.'
      );
    }
    item.interview = existing;
    item.application = existing.Application__r;
    item.application.Id = existing.Application__c;
    item.interviewerId = existing.Interviewer__c;
    item.interviewerName = existing.Interviewer__r.Name;
    item.startAt = existing.Start_Time__c;
    item.minutes = minutesBetween(existing);
    item.format = existing.Format__c;
    item.zone = RC_Clock.findZone(existing.Time_Zone__c ?? '') ??
      RC_Rules.getZone();
    if (wanted.changeType == CANCEL) {
      item.summary =
        'Cancel interview ' +
        existing.Name +
        '\nCandidate: ' +
        describeCandidate(item.application) +
        '\nInterviewer: ' +
        item.interviewerName +
        '\nWhen: ' +
        item.getPeriod() +
        '\nThis marks the calendar event as cancelled. Nobody is told.';
      return;
    }
    fillMove(item, wanted);
  }

  private void fillMove(Plan item, Order wanted) {
    requireOpen(
      item.application.Name,
      item.application.Stage__c,
      item.application.Job_Opening__r
    );
    if (item.interviewerId == null) {
      throw new RC_Rules.RecruitingException(
        'This interview has no interviewer. Cancel it and schedule a new one.'
      );
    }
    String oldPeriod = item.getPeriod();
    String oldFormat = item.format;
    if (RC_Rules.tidy(wanted.minutes) != '') {
      item.minutes = RC_Calendar.parseLength(wanted.minutes);
    }
    if (RC_Rules.tidy(wanted.format) != '' || item.format == null) {
      item.format = parseFormat(wanted.format);
    }
    item.zone = RC_Calendar.parseZone(wanted.timeZone, item.zone);
    item.startAt = parseStart(wanted, item);
    if (
      item.startAt == item.interview.Start_Time__c &&
      item.getEnd() == item.interview.End_Time__c &&
      item.format == oldFormat
    ) {
      throw new RC_Rules.RecruitingException(
        item.interview.Name + ' is already at that time.'
      );
    }
    Set<Id> ownIds = new Set<Id>{ item.interview.Id };
    if (item.interview.Event_Id__c instanceof Id) {
      ownIds.add((Id) item.interview.Event_Id__c);
    }
    requireFree(item, ownIds);
    item.summary =
      'Move interview ' +
      item.interview.Name +
      '\nCandidate: ' +
      describeCandidate(item.application) +
      '\nInterviewer: ' +
      item.interviewerName +
      '\nFrom: ' +
      oldPeriod +
      '\nTo: ' +
      item.getPeriod() +
      describeOtherZone(item, item.interview.Interviewer__r.TimeZoneSidKey) +
      '\nFormat: ' +
      item.format +
      '\nThis changes the event in the interviewer\'s calendar. Nobody is told.';
  }

  private void requireFree(Plan item, Set<Id> ownIds) {
    for (RC_Interview__c other : comingByApplication.get(item.application.Id)) {
      if (
        !ownIds.contains(other.Id) &&
        other.Start_Time__c < item.getEnd() &&
        other.End_Time__c > item.startAt
      ) {
        throw new RC_Rules.RecruitingException(
          'The candidate already has interview ' + other.Name + ' at that time.'
        );
      }
    }
    String problem = calendar.findProblem(
      item.interviewerId,
      item.startAt,
      item.minutes,
      ownIds
    );
    if (problem != null) {
      throw new RC_Rules.RecruitingException(
        problem +
          '\n' +
          calendar.listFree(
            item.interviewerId,
            RC_Clock.toLocalDate(item.startAt, RC_Rules.getZone()),
            item.minutes,
            item.zone
          )
      );
    }
    if (isSaving) {
      calendar.reserve(item.interviewerId, item.startAt, item.minutes);
      comingByApplication.get(item.application.Id)
        .add(
          new RC_Interview__c(
            Start_Time__c = item.startAt,
            End_Time__c = item.getEnd()
          )
        );
    }
  }

  private static SObject require(RC_Finder.Match match) {
    if (match.record == null) {
      throw new RC_Rules.RecruitingException(match.errorMessage);
    }
    return match.record;
  }

  private static void requireOpen(
    String applicationNumber,
    String stage,
    RC_Job_Opening__c opening
  ) {
    if (!RC_Rules.OPEN_STAGES.contains(stage)) {
      throw new RC_Rules.RecruitingException(
        applicationNumber +
          ' is in the stage ' +
          stage +
          ', so no interview can be arranged.'
      );
    }
    if (opening?.Status__c == 'Closed') {
      throw new RC_Rules.RecruitingException(
        'The opening ' +
          opening.Name +
          ' is closed, so no interview can be arranged.'
      );
    }
  }

  private static Datetime parseStart(Order wanted, Plan item) {
    Date day = RC_Clock.parseDate(wanted.day);
    Integer clock = RC_Clock.parseMinutes(wanted.startTime);
    if (clock == null) {
      throw new RC_Rules.RecruitingException(
        'What time does the interview start? For example 14:30.'
      );
    }
    Datetime startAt = RC_Clock.toInstant(day, clock, item.zone);
    if (startAt == null) {
      throw new RC_Rules.RecruitingException(
        'That time does not exist on that day, because the clocks change.'
      );
    }
    return startAt;
  }

  private static String parseFormat(String value) {
    String wanted = RC_Rules.tidy(value).replace('-', ' ');
    List<String> formats = new List<String>();
    for (
      Schema.PicklistEntry entry : RC_Interview__c.Format__c.getDescribe()
        .getPicklistValues()
    ) {
      if (entry.getValue().equalsIgnoreCase(wanted)) {
        return entry.getValue();
      }
      formats.add(entry.getValue());
    }
    throw new RC_Rules.RecruitingException(
      'How is the interview held? Choose one: ' +
        String.join(formats, ', ') +
        '.'
    );
  }

  private static Integer minutesBetween(RC_Interview__c item) {
    return (Integer) ((item.End_Time__c.getTime() -
    item.Start_Time__c.getTime()) / 60000);
  }

  private static String describeCandidate(RC_Application__c application) {
    return application.Candidate_Name__c +
      ' (' +
      application.Name +
      '), ' +
      application.Job_Opening__r.Name;
  }

  private static String describeOtherZone(Plan item, String otherZoneName) {
    TimeZone otherZone = RC_Clock.findZone(otherZoneName ?? '');
    if (
      otherZone == null ||
      otherZone.getOffset(item.startAt) == item.zone.getOffset(item.startAt)
    ) {
      return '';
    }
    return ', which is ' +
      RC_Clock.formatMoment(item.startAt, otherZone) +
      ' in the interviewer\'s time zone (' +
      otherZone.getID() +
      ')';
  }
}
