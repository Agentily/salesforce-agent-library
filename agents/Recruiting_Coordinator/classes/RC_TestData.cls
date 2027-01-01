/**
 * Creates the users and records used by the Recruiting_Coordinator tests. "Now"
 * is fixed on Monday 6 January 2031, 08:00 in Paris, where interview hours apply.
 */
@IsTest
public with sharing class RC_TestData {
  public static final Integer BULK_SIZE = 251;
  public static final String ACCESS = 'RC_Recruiting_Coordinator_Access';
  public static final String OPENING = 'Example Engineer';
  public static final String CANDIDATE = 'Sample Candidate One';
  public static final String ZONE = 'Europe/Paris';
  public static final Date MONDAY = Date.newInstance(2031, 1, 6);
  public static final String TUESDAY = '2031-01-07';
  private static final String RECRUITER = 'Recruiter Example';
  private static User interviewer;

  /** Fixes the time and the settings. Call it in every test method. */
  public static void useFixedSettings() {
    RC_Rules.fixedNow = Datetime.newInstanceGmt(2031, 1, 6, 7, 0, 0);
    RC_Rules.setting = new RC_Setting__mdt(
      Waiting_Days__c = 7,
      Team_Name__c = 'Example Hiring Team',
      Time_Zone__c = ZONE,
      Open_Time__c = '09:00',
      Close_Time__c = '17:00',
      Working_Days__c = 'Mon,Tue,Wed,Thu,Fri',
      Interview_Minutes__c = 45,
      Min_Notice_Hours__c = 4,
      Max_Days_Ahead__c = 60
    );
  }

  /**
   * Creates a recruiter with the packaged permission set and nothing else, one
   * opening and one application, both owned by the recruiter.
   */
  public static void createAll() {
    useFixedSettings();
    User recruiter = createUser(RECRUITER, ACCESS);
    System.runAs(new User(Id = UserInfo.getUserId())) {
      RC_Job_Opening__c opening = createOpening(OPENING, recruiter.Id);
      createApplication(opening, CANDIDATE, 'In Review');
    }
  }

  /**
   * Finds the recruiter made by createAll().
   * @return The user to pass to System.runAs
   */
  public static User getRecruiter() {
    return [SELECT Id FROM User WHERE LastName = :RECRUITER LIMIT 1];
  }

  /**
   * Gives the interviewer: the person who started the tests.
   * @return An active employee
   */
  public static User getInterviewer() {
    if (interviewer == null) {
      interviewer = [
        SELECT Hiring_Manager__r.Id, Hiring_Manager__r.Name
        FROM RC_Job_Opening__c
        WHERE Name = :OPENING
        LIMIT 1
      ]
      .Hiring_Manager__r;
    }
    return interviewer;
  }

  /**
   * Gives the application made by createAll().
   * @return The application
   */
  public static RC_Application__c getApplication() {
    return [
      SELECT Name, OwnerId, Job_Opening__c, Stage__c, Stage_Changed_On__c
      FROM RC_Application__c
      WHERE Candidate_Name__c = :CANDIDATE
      LIMIT 1
    ];
  }

  /**
   * Creates a user with minimum access.
   * @param lastName Last name
   * @param permissionSetName Permission set to assign, or null for none
   * @return The user
   */
  public static User createUser(String lastName, String permissionSetName) {
    User person = new User(
      Alias = 'rctest',
      LastName = lastName,
      Email = 'recruiting@example.com',
      Username = 'rc.' +
        UserInfo.getOrganizationId() +
        '.' +
        lastName.deleteWhitespace().toLowerCase() +
        '@recruiting.example.com',
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name IN ('Minimum Access - Salesforce', 'Standard User')
        ORDER BY Name
        LIMIT 1
      ]
      .Id,
      TimeZoneSidKey = ZONE,
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US'
    );
    insert person;
    if (permissionSetName != null) {
      insert new PermissionSetAssignment(
        AssigneeId = person.Id,
        PermissionSetId = [
          SELECT Id
          FROM PermissionSet
          WHERE Name = :permissionSetName
          LIMIT 1
        ]
        .Id
      );
    }
    return person;
  }

  /**
   * Creates an open job opening. The person who runs the code is the hiring manager.
   * @param title Job title
   * @param ownerId Owner
   * @return The opening
   */
  public static RC_Job_Opening__c createOpening(String title, Id ownerId) {
    RC_Job_Opening__c opening = new RC_Job_Opening__c(
      Name = title,
      OwnerId = ownerId,
      Status__c = 'Open',
      Location__c = 'Example City',
      Work_Arrangement__c = 'Hybrid',
      Hiring_Manager__c = UserInfo.getUserId(),
      Closing_Date__c = MONDAY.addDays(30)
    );
    insert opening;
    return opening;
  }

  /**
   * Creates an application.
   * @param opening The opening, with its owner
   * @param candidateName Name of the candidate
   * @param stage Stage
   * @return The application, owned like the opening
   */
  public static RC_Application__c createApplication(
    RC_Job_Opening__c opening,
    String candidateName,
    String stage
  ) {
    return createApplications(
      opening,
      new List<String>{ candidateName },
      stage
    )[0];
  }

  /**
   * Creates applications, received and last moved today.
   * @param opening The opening, with its owner
   * @param candidateNames One application is created for each name
   * @param stage Stage
   * @return The applications, owned like the opening
   */
  public static List<RC_Application__c> createApplications(
    RC_Job_Opening__c opening,
    List<String> candidateNames,
    String stage
  ) {
    List<RC_Application__c> applications = new List<RC_Application__c>();
    for (String candidateName : candidateNames) {
      applications.add(
        new RC_Application__c(
          OwnerId = opening.OwnerId,
          Job_Opening__c = opening.Id,
          Candidate_Name__c = candidateName,
          Candidate_Email__c = 'candidate@example.com',
          Received_On__c = MONDAY,
          Stage__c = stage
        )
      );
    }
    insert applications;
    return applications;
  }

  /**
   * Changes fields of the application made by createAll().
   * @param changes The application with the fields to change, without an Id
   */
  public static void changeApplication(RC_Application__c changes) {
    changes.Id = getApplication().Id;
    update changes;
  }

  /**
   * Creates a scheduled interview for the application made by createAll(), without an event.
   * @param interviewerId Interviewer
   * @param dayOffset Days after the fixed Monday
   * @param parisHour Hour of the start in Paris, in winter
   * @return The interview with its number
   */
  public static RC_Interview__c createInterview(
    Id interviewerId,
    Integer dayOffset,
    Integer parisHour
  ) {
    Datetime startAt = at(dayOffset, parisHour);
    RC_Interview__c interview = new RC_Interview__c(
      Application__c = getApplication().Id,
      Interviewer__c = interviewerId,
      Start_Time__c = startAt,
      End_Time__c = startAt.addMinutes(45),
      Time_Zone__c = ZONE,
      Format__c = 'Video',
      Status__c = 'Scheduled'
    );
    insert interview;
    return [SELECT Name FROM RC_Interview__c WHERE Id = :interview.Id LIMIT 1];
  }

  /**
   * Puts an event in a calendar.
   * @param ownerId Calendar owner
   * @param dayOffset Days after the fixed Monday
   * @param parisHour Hour of the start in Paris, in winter
   * @param showAs Busy or Free
   */
  public static void createEvent(
    Id ownerId,
    Integer dayOffset,
    Integer parisHour,
    String showAs
  ) {
    Datetime startAt = at(dayOffset, parisHour);
    insert new Event(
      OwnerId = ownerId,
      Subject = 'Secret example appointment',
      StartDateTime = startAt,
      EndDateTime = startAt.addHours(1),
      ShowAs = showAs
    );
  }

  /**
   * Gives a moment near the fixed Monday.
   * @param dayOffset Days after it
   * @param parisHour Hour in Paris, in winter
   * @return The moment
   */
  public static Datetime at(Integer dayOffset, Integer parisHour) {
    return Datetime.newInstanceGmt(
      MONDAY.addDays(dayOffset),
      Time.newInstance(parisHour - 1, 0, 0, 0)
    );
  }
}
