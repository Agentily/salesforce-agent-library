/**
 * The only elevated-access class of Website_Lead_Concierge.
 *
 * Why `without sharing` and SYSTEM_MODE: anyone on the internet can reach the
 * agent user, so that user gets no access to leads, contacts, events or
 * enquiries. Every read and write the agent needs is a narrow method here, with
 * no rules of its own. Callers must keep these promises:
 *  - existing leads and contacts are only tested for a matching email address, to
 *    flag a possible duplicate for staff. The visitor is never told;
 *  - existing leads and contacts are never changed;
 *  - calendar entries are read as start and end times only.
 */
public without sharing class WL_SystemAccess {
  /**
   * Makes other saves with the same key wait until this transaction ends.
   * @param lockKey 'leads', or the user Id of the calendar owner
   */
  public static void lock(String lockKey) {
    Database.upsert(
      new WL_Lock__c(Lock_Key__c = lockKey),
      WL_Lock__c.Lock_Key__c,
      AccessLevel.SYSTEM_MODE
    );
  }

  /**
   * Reads the settings with SOQL, because getInstance() cuts long text at 255 characters.
   * @return The Default setting, or an empty one if it does not exist
   */
  public static WL_Setting__mdt getSetting() {
    List<WL_Setting__mdt> settings = [
      SELECT
        Consent_Text__c,
        Lead_Owner__c,
        Lead_Source__c,
        Max_Leads_Per_Day__c,
        Max_Meetings_Per_Day__c,
        Calendar_Owner__c,
        Time_Zone__c,
        Open_Time__c,
        Close_Time__c,
        Working_Days__c,
        Slot_Minutes__c,
        Min_Notice_Hours__c,
        Max_Days_Ahead__c
      FROM WL_Setting__mdt
      WHERE DeveloperName = 'Default'
      WITH SYSTEM_MODE
      LIMIT 1
    ];
    return settings.isEmpty() ? new WL_Setting__mdt() : settings[0];
  }

  /**
   * Reads approved answers with SOQL, because getAll() cuts long text at 255 characters.
   * @param maxRows Most answers to return
   * @return Active answers, ordered by label
   */
  public static List<WL_Answer__mdt> getActiveAnswers(Integer maxRows) {
    return [
      SELECT Question__c, Answer__c, Is_Sample__c
      FROM WL_Answer__mdt
      WHERE Active__c = TRUE
      WITH SYSTEM_MODE
      ORDER BY MasterLabel
      LIMIT :maxRows
    ];
  }

  /**
   * Counts recent enquiries, for the daily limit.
   * @param since Start of the period
   * @return Number of enquiries saved since then
   */
  public static Integer countEnquiries(Datetime since) {
    return [
      SELECT COUNT()
      FROM WL_Enquiry__c
      WHERE CreatedDate > :since
      WITH SYSTEM_MODE
    ];
  }

  /**
   * Counts recent meetings, for the daily limit.
   * @param since Start of the period
   * @return Number of meetings booked since then
   */
  public static Integer countMeetings(Datetime since) {
    return [
      SELECT COUNT()
      FROM WL_Enquiry__c
      WHERE Meeting_Booked_At__c > :since
      WITH SYSTEM_MODE
    ];
  }

  /**
   * Finds enquiries by messaging session.
   * @param sessionIds Messaging session Ids from the platform
   * @return Enquiries made in those sessions, by session Id
   */
  public static Map<String, WL_Enquiry__c> getEnquiriesBySession(
    Set<String> sessionIds
  ) {
    Map<String, WL_Enquiry__c> enquiriesBySession = new Map<String, WL_Enquiry__c>();
    for (WL_Enquiry__c enquiry : [
      SELECT Session_Key__c, Booking_Key__c
      FROM WL_Enquiry__c
      WHERE Session_Key__c IN :sessionIds AND Session_Key__c != NULL
      WITH SYSTEM_MODE
    ]) {
      enquiriesBySession.put(enquiry.Session_Key__c, enquiry);
    }
    return enquiriesBySession;
  }

  /**
   * Finds enquiries by booking key.
   * @param bookingKeys Random keys that stay inside the agent
   * @return Enquiries with those keys, by key
   */
  public static Map<String, WL_Enquiry__c> getEnquiriesByBookingKey(
    Set<String> bookingKeys
  ) {
    Map<String, WL_Enquiry__c> enquiriesByKey = new Map<String, WL_Enquiry__c>();
    for (WL_Enquiry__c enquiry : [
      SELECT
        Name,
        Booking_Key__c,
        Event_Id__c,
        Lead__c,
        Lead__r.Name,
        Lead__r.Company,
        Lead__r.IsConverted
      FROM WL_Enquiry__c
      WHERE Booking_Key__c IN :bookingKeys AND Booking_Key__c != NULL
      WITH SYSTEM_MODE
    ]) {
      enquiriesByKey.put(enquiry.Booking_Key__c, enquiry);
    }
    return enquiriesByKey;
  }

  /**
   * For the staff-only duplicate flag. Never pass the result to the visitor.
   * @param emails Lower-case email addresses
   * @return Those that an existing lead or contact already has
   */
  public static Set<String> getKnownEmails(Set<String> emails) {
    Set<String> knownEmails = new Set<String>();
    for (AggregateResult match : [
      SELECT Email address
      FROM Lead
      WHERE Email IN :emails
      WITH SYSTEM_MODE
      GROUP BY Email
    ]) {
      knownEmails.add(((String) match.get('address')).toLowerCase());
    }
    for (AggregateResult match : [
      SELECT Email address
      FROM Contact
      WHERE Email IN :emails
      WITH SYSTEM_MODE
      GROUP BY Email
    ]) {
      knownEmails.add(((String) match.get('address')).toLowerCase());
    }
    return knownEmails;
  }

  /**
   * Finds a user named in the settings.
   * @param username Username from the settings
   * @return The active user, or null
   */
  public static User getActiveUser(String username) {
    List<User> users = [
      SELECT Id, TimeZoneSidKey
      FROM User
      WHERE Username = :username AND IsActive = TRUE
      WITH SYSTEM_MODE
      LIMIT 1
    ];
    return users.isEmpty() ? null : users[0];
  }

  /**
   * Finds a queue named in the settings.
   * @param developerName Queue developer name from the settings
   * @return The queue Id, or null
   */
  public static Id getQueueId(String developerName) {
    List<Group> queues = [
      SELECT Id
      FROM Group
      WHERE Type = 'Queue' AND DeveloperName = :developerName
      WITH SYSTEM_MODE
      LIMIT 1
    ];
    return queues.isEmpty() ? null : queues[0].Id;
  }

  /**
   * Everything that blocks time on one calendar, as times only.
   * @param ownerId Calendar owner
   * @param fromAt Start of the period
   * @param toAt End of the period
   * @return Events with start and end fields, and nothing about their content
   */
  public static List<Event> getBusyTimes(
    Id ownerId,
    Datetime fromAt,
    Datetime toAt
  ) {
    // All-day events are stored as midnight GMT, so look one day wider for them.
    Date firstDay = fromAt.dateGmt().addDays(-1);
    Date lastDay = toAt.dateGmt().addDays(1);
    Datetime firstMidnight = Datetime.newInstanceGmt(
      firstDay,
      Time.newInstance(0, 0, 0, 0)
    );
    return [
      SELECT IsAllDayEvent, ActivityDate, StartDateTime, EndDateTime
      FROM Event
      WHERE
        OwnerId = :ownerId
        AND IsRecurrence = FALSE
        AND ShowAs != 'Free'
        AND ((IsAllDayEvent = FALSE
        AND StartDateTime < :toAt
        AND EndDateTime > :fromAt)
        OR (IsAllDayEvent = TRUE
        AND ActivityDate <= :lastDay
        AND EndDateTime >= :firstMidnight))
      WITH SYSTEM_MODE
    ];
  }

  /**
   * Inserts new leads. One that a rule refuses does not stop the others.
   * @param leads New leads
   * @param useAssignmentRule Whether the active assignment rule picks the owner
   * @return One result per lead, in the same order
   */
  public static List<Database.SaveResult> insertLeads(
    List<Lead> leads,
    Boolean useAssignmentRule
  ) {
    Database.DMLOptions options = new Database.DMLOptions();
    options.optAllOrNone = false;
    // Staff merge duplicates. The visitor must not notice that there is one.
    options.DuplicateRuleHeader.allowSave = true;
    options.AssignmentRuleHeader.useDefaultRule = useAssignmentRule;
    options.EmailHeader.triggerAutoResponseEmail = false;
    options.EmailHeader.triggerUserEmail = false;
    options.EmailHeader.triggerOtherEmail = false;
    return Database.insert(leads, options, AccessLevel.SYSTEM_MODE);
  }

  /**
   * Inserts meetings without sending any email.
   * @param meetings New events
   */
  public static void insertMeetings(List<Event> meetings) {
    Database.DMLOptions options = new Database.DMLOptions();
    options.optAllOrNone = true;
    options.EmailHeader.triggerUserEmail = false;
    options.EmailHeader.triggerOtherEmail = false;
    Database.insert(meetings, options, AccessLevel.SYSTEM_MODE);
  }

  /**
   * Saves enquiry records, all or none.
   * @param enquiries New or changed enquiries
   */
  public static void saveEnquiries(List<WL_Enquiry__c> enquiries) {
    Database.upsert(enquiries, AccessLevel.SYSTEM_MODE);
  }
}
