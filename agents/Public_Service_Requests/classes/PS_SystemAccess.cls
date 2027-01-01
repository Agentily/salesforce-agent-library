/**
 * The only elevated-access class of Public_Service_Requests.
 *
 * Why `without sharing` and SYSTEM_MODE: anyone on the internet can reach the
 * agent user, so that user gets no access to cases or any other object. Every
 * read and write the agent needs is a narrow method here, with no rules of its
 * own. Callers must keep these promises:
 *  - only cases opened by this agent are read, and existing ones never changed;
 *  - a status is given only after PS_TrackingCode has matched the secret code;
 *  - of a possible duplicate, the visitor learns only that there is one.
 */
public without sharing class PS_SystemAccess {
  /**
   * Makes other saves wait until this transaction ends, so the limits hold.
   * @param guardKey Name of the lock
   */
  public static void lock(String guardKey) {
    Database.upsert(
      new PS_Guard__c(Guard_Key__c = guardKey),
      PS_Guard__c.Guard_Key__c,
      AccessLevel.SYSTEM_MODE
    );
  }

  /**
   * Reads the settings with SOQL, because getInstance() cuts long text at 255 characters.
   * @return The Default setting, or an empty one if it does not exist
   */
  public static PS_Setting__mdt getSetting() {
    List<PS_Setting__mdt> settings = [
      SELECT
        Emergency_Text__c,
        Danger_Words__c,
        Other_Contact_Text__c,
        Contact_Use_Text__c,
        Case_Owner__c,
        Case_Origin__c,
        Max_Requests_Per_Day__c,
        Max_Requests_Per_Conversation__c,
        Max_Failed_Checks__c,
        Pause_Minutes__c
      FROM PS_Setting__mdt
      WHERE DeveloperName = 'Default'
      WITH SYSTEM_MODE
      LIMIT 1
    ];
    return settings.isEmpty() ? new PS_Setting__mdt() : settings[0];
  }

  /**
   * Reads the request types that residents can choose.
   * @param maxRows Most types to return
   * @return Active types, ordered by label
   */
  public static List<PS_Request_Type__mdt> getActiveTypes(Integer maxRows) {
    return [
      SELECT
        DeveloperName,
        MasterLabel,
        Covers__c,
        Location_Question__c,
        Detail_1_Label__c,
        Detail_1_Question__c,
        Detail_2_Label__c,
        Detail_2_Question__c,
        Detail_3_Label__c,
        Detail_3_Question__c,
        Target_Working_Days__c,
        Mention_Duplicates__c,
        Is_Sample__c
      FROM PS_Request_Type__mdt
      WHERE Active__c = TRUE
      WITH SYSTEM_MODE
      ORDER BY MasterLabel
      LIMIT :maxRows
    ];
  }

  /**
   * Reads approved answers with SOQL, because getAll() cuts long text at 255 characters.
   * @param maxRows Most answers to return
   * @return Active answers, ordered by label
   */
  public static List<PS_Answer__mdt> getActiveAnswers(Integer maxRows) {
    return [
      SELECT Question__c, Answer__c, Is_Sample__c
      FROM PS_Answer__mdt
      WHERE Active__c = TRUE
      WITH SYSTEM_MODE
      ORDER BY MasterLabel
      LIMIT :maxRows
    ];
  }

  /**
   * Counts recent requests, for the daily limit.
   * @param since Start of the period
   * @return Number of cases this agent opened since then
   */
  public static Integer countRequests(Datetime since) {
    return [
      SELECT COUNT()
      FROM Case
      WHERE CreatedDate > :since AND PS_Submission_Key__c != NULL
      WITH SYSTEM_MODE
    ];
  }

  /**
   * Counts requests by messaging session, for the limit per conversation.
   * @param sessionKeys Messaging session Ids from the platform
   * @return Number of requests by session Id
   */
  public static Map<String, Integer> countRequestsBySession(
    Set<String> sessionKeys
  ) {
    Map<String, Integer> counts = new Map<String, Integer>();
    for (AggregateResult sessionTotal : [
      SELECT PS_Session_Key__c sessionKey, COUNT(Id) total
      FROM Case
      WHERE PS_Session_Key__c IN :sessionKeys AND PS_Session_Key__c != NULL
      WITH SYSTEM_MODE
      GROUP BY PS_Session_Key__c
    ]) {
      counts.put(
        (String) sessionTotal.get('sessionKey'),
        (Integer) sessionTotal.get('total')
      );
    }
    return counts;
  }

  /**
   * Finds submissions that were already saved.
   * @param submissionKeys Random keys made when the details were checked
   * @return Those that a case already has
   */
  public static Set<String> getSavedSubmissions(Set<String> submissionKeys) {
    Set<String> savedKeys = new Set<String>();
    for (Case saved : [
      SELECT PS_Submission_Key__c
      FROM Case
      WHERE PS_Submission_Key__c IN :submissionKeys
      WITH SYSTEM_MODE
    ]) {
      savedKeys.add(saved.PS_Submission_Key__c);
    }
    return savedKeys;
  }

  /**
   * Finds open requests of the same type at the same place.
   * @param matchKeys Keys from PS_ServiceRequest.getMatchKey
   * @return The oldest open case for each key
   */
  public static Map<String, Id> getOpenMatches(Set<String> matchKeys) {
    Map<String, Id> matches = new Map<String, Id>();
    for (Case openCase : [
      SELECT Id, PS_Match_Key__c
      FROM Case
      WHERE
        PS_Match_Key__c IN :matchKeys
        AND PS_Match_Key__c != NULL
        AND IsClosed = FALSE
      WITH SYSTEM_MODE
      ORDER BY CreatedDate
      LIMIT 2000
    ]) {
      if (!matches.containsKey(openCase.PS_Match_Key__c)) {
        matches.put(openCase.PS_Match_Key__c, openCase.Id);
      }
    }
    return matches;
  }

  /**
   * Finds cases by reference. Reads only what a resident may see, and the hash.
   * @param references Case numbers
   * @return Cases that this agent opened, by case number
   */
  public static Map<String, Case> getCasesByReference(Set<String> references) {
    Map<String, Case> casesByReference = new Map<String, Case>();
    for (Case found : [
      SELECT
        CaseNumber,
        Status,
        IsClosed,
        CreatedDate,
        ClosedDate,
        PS_Request_Type__c,
        PS_Public_Update__c,
        PS_Tracking_Hash__c
      FROM Case
      WHERE CaseNumber IN :references AND PS_Tracking_Hash__c != NULL
      WITH SYSTEM_MODE
    ]) {
      casesByReference.put(found.CaseNumber, found);
    }
    return casesByReference;
  }

  /**
   * Finds the status that new cases get.
   * @return Label of the default case status
   */
  public static String getDefaultStatus() {
    return [
      SELECT ApiName
      FROM CaseStatus
      WHERE IsDefault = TRUE
      WITH SYSTEM_MODE
      LIMIT 1
    ]
    ?.ApiName;
  }

  /**
   * Reads and locks the counts of failed checks.
   * @param guardKeys Case Ids and messaging session Ids
   * @return Existing counters, by key
   */
  public static Map<String, PS_Guard__c> getGuards(Set<String> guardKeys) {
    Map<String, PS_Guard__c> guards = new Map<String, PS_Guard__c>();
    for (PS_Guard__c guard : [
      SELECT Guard_Key__c, Failed_Checks__c, Paused_Until__c
      FROM PS_Guard__c
      WHERE Guard_Key__c IN :guardKeys
      WITH SYSTEM_MODE
      FOR UPDATE
    ]) {
      guards.put(guard.Guard_Key__c, guard);
    }
    return guards;
  }

  /**
   * Saves the counts of failed checks.
   * @param guards New or changed counters
   */
  public static void saveGuards(List<PS_Guard__c> guards) {
    Database.upsert(guards, AccessLevel.SYSTEM_MODE);
  }

  /**
   * Finds the user or queue named in the settings.
   * @param ownerName Username, or developer name of a case queue
   * @return Id of the active user or the queue, or null
   */
  public static Id getOwnerId(String ownerName) {
    for (User owner : [
      SELECT Id
      FROM User
      WHERE Username = :ownerName AND IsActive = TRUE
      WITH SYSTEM_MODE
      LIMIT 1
    ]) {
      return owner.Id;
    }
    for (QueueSobject queue : [
      SELECT QueueId
      FROM QueueSobject
      WHERE SobjectType = 'Case' AND Queue.DeveloperName = :ownerName
      WITH SYSTEM_MODE
      LIMIT 1
    ]) {
      return queue.QueueId;
    }
    return null;
  }

  /**
   * Inserts new cases, all or none, without sending any email.
   * @param cases New cases
   * @param useAssignmentRule Whether the active assignment rule picks the owner
   */
  public static void insertCases(List<Case> cases, Boolean useAssignmentRule) {
    Database.DMLOptions options = new Database.DMLOptions();
    options.optAllOrNone = true;
    options.AssignmentRuleHeader.useDefaultRule = useAssignmentRule;
    options.EmailHeader.triggerAutoResponseEmail = false;
    options.EmailHeader.triggerUserEmail = false;
    options.EmailHeader.triggerOtherEmail = false;
    Database.insert(cases, options, AccessLevel.SYSTEM_MODE);
  }

  /**
   * Reads the numbers Salesforce gave to new cases.
   * @param cases Cases that were just inserted
   * @return Their case numbers, by Id
   */
  public static Map<Id, String> getReferences(List<Case> cases) {
    Map<Id, String> references = new Map<Id, String>();
    for (Case saved : [
      SELECT CaseNumber
      FROM Case
      WHERE Id IN :cases
      WITH SYSTEM_MODE
    ]) {
      references.put(saved.Id, saved.CaseNumber);
    }
    return references;
  }
}
