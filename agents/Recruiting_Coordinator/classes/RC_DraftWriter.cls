/**
 * Writes candidate updates from fixed wording and recorded facts. A decision is
 * only ever the one a person recorded on the application, and no reason for it is
 * given. Edit the wording here. A person must review every draft.
 */
public with sharing class RC_DraftWriter {
  private static final String RECEIVED = 'received';
  private static final String INTERVIEW = 'interview';
  private static final String DELAY = 'delay';
  private static final String DECISION = 'decision';
  private static final String DEFAULT_SENDER = 'The recruiting team';
  private static final String NOT_PROGRESSING = 'Not Progressing';
  private static final Integer MAX_ROWS = 2000;
  /** Stages that can go with each decision. */
  private static final Map<String, Set<String>> STAGES_BY_DECISION = new Map<String, Set<String>>{
    'Progressing' => new Set<String>{
      'New',
      'In Review',
      'Interview',
      'Offer'
    },
    'Not Progressing' => new Set<String>{
      'New',
      'In Review',
      'Interview',
      'Rejected'
    },
    'Offer' => new Set<String>{ 'Interview', 'In Review', 'Offer' }
  };
  private static final Map<String, String> WORDING_BY_DECISION = new Map<String, String>{
    'Progressing' => 'We would like to take your application to the next stage. We will contact you about what happens next.',
    'Not Progressing' => 'We are sorry to tell you that we will not be taking your application further. Thank you for your interest and for the time you gave to it.',
    'Offer' => 'We would like to offer you this job. We will contact you with the details. This message is not a contract.'
  };

  /** Calendar events of the coming interviews, by interview. Read again on every write(). */
  private static Map<Id, Event> eventsByInterview = new Map<Id, Event>();

  /** What the user asked for. */
  public class Order {
    public String application;
    public String kind;

    /**
     * Sets both values.
     * @param application Candidate name, application number or record Id
     * @param kind received, interview, delay or decision
     */
    public Order(String application, String kind) {
      this.application = application;
      this.kind = kind;
    }
  }

  /** A checked draft, or why there is none. */
  public class Draft {
    public RC_Application__c application;
    public String kind;
    public String subject;
    public String letter;
    /** Everything the user is shown and agrees to. */
    public String proposal = '';
    public String errorMessage = '';
  }

  /**
   * Gives the name that signs messages.
   * @return The team name in the setting, or a neutral one
   */
  public static String getSender() {
    String team = RC_Rules.tidy(RC_Rules.getSetting().Team_Name__c);
    return team == '' ? DEFAULT_SENDER : team;
  }

  /**
   * Writes and checks drafts. Saves nothing.
   * @param orders The updates asked for
   * @return One draft for each order, in the same order
   */
  public static List<Draft> write(List<Order> orders) {
    List<String> references = new List<String>();
    for (Order item : orders) {
      references.add(item.application);
    }
    List<RC_Finder.Match> matches = RC_Finder.findApplications(references);
    Map<Id, List<RC_Interview__c>> interviewsByApplication = loadInterviews(
      matches
    );
    List<Draft> drafts = new List<Draft>();
    for (Integer i = 0; i < orders.size(); i++) {
      Draft item = new Draft();
      try {
        fill(item, orders[i], matches[i], interviewsByApplication);
      } catch (RC_Rules.RecruitingException refusal) {
        item.errorMessage = refusal.getMessage();
      }
      drafts.add(item);
    }
    refuseDuplicates(drafts);
    return drafts;
  }

  private static void fill(
    Draft item,
    Order wanted,
    RC_Finder.Match match,
    Map<Id, List<RC_Interview__c>> interviewsByApplication
  ) {
    if (match.record == null) {
      throw new RC_Rules.RecruitingException(match.errorMessage);
    }
    item.application = (RC_Application__c) match.record;
    item.kind = RC_Rules.tidy(wanted.kind).toLowerCase();
    String body = writeBody(
      item,
      interviewsByApplication.get(item.application.Id)
    );
    String title = item.application.Job_Opening__r.Name.normalizeSpace();
    item.subject =
      'Candidate update draft (' +
      item.kind +
      '): ' +
      item.application.Name;
    item.letter =
      'Subject: Your application for ' +
      title +
      '\n\nDear ' +
      item.application.Candidate_Name__c.normalizeSpace() +
      ',\n\n' +
      body +
      '\n\nKind regards,\n' +
      getSender();
    item.proposal =
      'For: ' +
      item.application.Name +
      ', ' +
      item.application.Candidate_Name__c.normalizeSpace() +
      '\nKind of update: ' +
      item.kind +
      (item.kind == DECISION
        ? '\nDecision recorded by a person: ' + item.application.Decision__c
        : '') +
      '\n\n' +
      item.letter;
  }

  private static String writeBody(
    Draft item,
    List<RC_Interview__c> interviews
  ) {
    String stage = item.application.Stage__c;
    if (stage == 'Withdrawn') {
      throw new RC_Rules.RecruitingException(
        item.application.Name + ' was withdrawn, so no update is written.'
      );
    }
    if (item.kind == DECISION) {
      return writeDecision(item.application);
    }
    if (item.kind != RECEIVED && item.kind != INTERVIEW && item.kind != DELAY) {
      throw new RC_Rules.RecruitingException(
        'Which update? Choose one: application received, interview details, delay, or decision.'
      );
    }
    if (
      !RC_Rules.OPEN_STAGES.contains(stage) ||
      item.application.Decision__c == NOT_PROGRESSING
    ) {
      throw new RC_Rules.RecruitingException(
        item.application.Name +
          ' has the stage ' +
          stage +
          ' and the decision ' +
          (item.application.Decision__c ?? 'none') +
          ', so this update would mislead the candidate.'
      );
    }
    if (item.kind == RECEIVED) {
      return 'Thank you for your application. We received it' +
        (item.application.Received_On__c == null
          ? ''
          : ' on ' + RC_Clock.formatDate(item.application.Received_On__c)) +
        '. We will contact you when there is news.';
    }
    return item.kind == DELAY
      ? 'Your application is taking longer than we would like, and we are sorry to keep you waiting. There is no decision to share yet. We will contact you when there is news.'
      : writeInterviews(item.application, interviews);
  }

  private static String writeDecision(RC_Application__c application) {
    if (application.Decision__c == null) {
      throw new RC_Rules.RecruitingException(
        'No decision is recorded on ' +
          application.Name +
          '. A person must record it on the application first.'
      );
    }
    if (
      !STAGES_BY_DECISION.containsKey(application.Decision__c) ||
      !STAGES_BY_DECISION.get(application.Decision__c)
        .contains(application.Stage__c)
    ) {
      throw new RC_Rules.RecruitingException(
        'On ' +
          application.Name +
          ' the decision is ' +
          application.Decision__c +
          ' but the stage is ' +
          application.Stage__c +
          '. A person must check and correct the record first.'
      );
    }
    return WORDING_BY_DECISION.get(application.Decision__c);
  }

  private static String writeInterviews(
    RC_Application__c application,
    List<RC_Interview__c> interviews
  ) {
    if (interviews.isEmpty()) {
      throw new RC_Rules.RecruitingException(
        application.Name + ' has no coming interview to write about.'
      );
    }
    requireSameAsCalendar(interviews);
    List<String> lines = new List<String>();
    for (RC_Interview__c item : interviews) {
      lines.add(
        RC_Rules.formatPeriod(
            item.Start_Time__c,
            item.End_Time__c,
            item.Time_Zone__c
          ) +
          '\nFormat: ' +
          (item.Format__c ?? 'to be confirmed') +
          '\nInterviewer: ' +
          (item.Interviewer__r.Name ?? 'to be confirmed')
      );
    }
    return (lines.size() == 1
        ? 'We would like to confirm your interview:\n\n'
        : 'We would like to confirm your interviews:\n\n') +
      String.join(lines, '\n\n') +
      '\n\nPlease tell us if you can\'t come, or if there is anything we can do to help you take part.';
  }

  /** A person may have moved or deleted the event by hand. Then nobody knows which time is right. */
  private static void requireSameAsCalendar(List<RC_Interview__c> interviews) {
    for (RC_Interview__c item : interviews) {
      Event entry = eventsByInterview.get(item.Id);
      if (
        item.Event_Id__c != null &&
        (entry?.StartDateTime != item.Start_Time__c ||
        entry?.EndDateTime != item.End_Time__c)
      ) {
        throw new RC_Rules.RecruitingException(
          'The calendar event of ' +
            item.Name +
            ' was changed or deleted by hand, so the time may be wrong. A person must check it first.'
        );
      }
    }
  }

  private static Map<Id, List<RC_Interview__c>> loadInterviews(
    List<RC_Finder.Match> matches
  ) {
    Map<Id, List<RC_Interview__c>> interviewsByApplication = new Map<Id, List<RC_Interview__c>>();
    for (RC_Finder.Match match : matches) {
      if (match.record != null) {
        interviewsByApplication.put(
          match.record.Id,
          new List<RC_Interview__c>()
        );
      }
    }
    if (interviewsByApplication.isEmpty()) {
      return interviewsByApplication;
    }
    List<RC_Interview__c> allInterviews = new List<RC_Interview__c>();
    for (RC_Interview__c item : [
      SELECT
        Name,
        Event_Id__c,
        Application__c,
        Start_Time__c,
        End_Time__c,
        Time_Zone__c,
        Format__c,
        Interviewer__r.Name
      FROM RC_Interview__c
      WHERE
        Application__c IN :interviewsByApplication.keySet()
        AND Status__c = :RC_Rules.SCHEDULED
        AND Start_Time__c > :RC_Rules.getNow()
        AND End_Time__c != NULL
      WITH USER_MODE
      ORDER BY Start_Time__c
      LIMIT :MAX_ROWS
    ]) {
      interviewsByApplication.get(item.Application__c).add(item);
      allInterviews.add(item);
    }
    eventsByInterview = RC_SystemAccess.getEventsByInterview(allInterviews);
    return interviewsByApplication;
  }

  private static void refuseDuplicates(List<Draft> drafts) {
    Set<Id> applicationIds = new Set<Id>();
    Set<String> subjects = new Set<String>();
    for (Draft item : drafts) {
      if (item.errorMessage == '') {
        applicationIds.add(item.application.Id);
        subjects.add(item.subject);
      }
    }
    if (subjects.isEmpty()) {
      return;
    }
    Set<String> openSubjects = RC_SystemAccess.getOpenDraftSubjects(
      applicationIds,
      subjects
    );
    for (Draft item : drafts) {
      if (item.errorMessage == '' && openSubjects.contains(item.subject)) {
        item.errorMessage =
          item.application.Name +
          ' already has a draft of this kind waiting for review. A person must complete or delete that task before there can be a new one.';
      }
    }
  }
}
