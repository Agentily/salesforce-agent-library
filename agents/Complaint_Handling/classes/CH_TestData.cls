/** Creates the records and requests used by the Complaint_Handling tests. */
@IsTest
public with sharing class CH_TestData {
  public static final Integer BULK_SIZE = 251;
  public static final String ACCOUNT_NAME = 'Alder Example Ltd';
  public static final String PERSON_NAME = 'Ann Example-Alder';
  public static final String EMAIL = 'ann.alder@example.com';
  public static final String HAPPENED = 'The parcel arrived open and two cups were broken.';
  public static final String OUTCOME = 'Two new cups.';
  public static final String ACCESS = 'CH_Complaint_Handling_Access';
  private static final String RUNNER_NAME = 'Complaints Runner Example';

  /**
   * Creates the user the tests run as: the profile of the user who started them,
   * plus the packaged access, which even administrators lack after a deploy.
   * Call it from @TestSetup.
   */
  public static void createRunner() {
    insertUser(UserInfo.getProfileId(), RUNNER_NAME, ACCESS);
  }

  /**
   * Finds the user made by createRunner().
   * @return The user to pass to System.runAs
   */
  public static User getRunner() {
    return [SELECT Id FROM User WHERE LastName = :RUNNER_NAME LIMIT 1];
  }

  /**
   * Creates a service user who has almost no access.
   * @param permissionSetName Permission set to assign, or null for none
   * @return A user with minimum access
   */
  public static User createUser(String permissionSetName) {
    Id profileId = [
      SELECT Id
      FROM Profile
      WHERE Name IN ('Minimum Access - Salesforce', 'Standard User')
      ORDER BY Name
      LIMIT 1
    ]
    .Id;
    User person;
    // Users and records can't be created in one transaction, except this way.
    System.runAs(new User(Id = UserInfo.getUserId())) {
      person = insertUser(profileId, 'Service Example', permissionSetName);
    }
    return person;
  }

  /**
   * Replaces the packaged deadline settings for one test.
   * @param acknowledgementDays Days to acknowledge
   * @param finalDays Days to send the final response
   * @param isWorkingDays Whether only Monday to Friday count
   * @param isSample Whether the values are still samples
   */
  public static void useSettings(
    Integer acknowledgementDays,
    Integer finalDays,
    Boolean isWorkingDays,
    Boolean isSample
  ) {
    CH_Deadlines.setting = new CH_Complaint_Setting__mdt(
      Acknowledgement_Days__c = acknowledgementDays,
      Final_Response_Days__c = finalDays,
      Soon_Due_Days__c = 3,
      Use_Working_Days__c = isWorkingDays,
      Is_Sample__c = isSample,
      Review_Contact__c = null
    );
  }

  /**
   * Creates one account with one contact.
   * @return The contact
   */
  public static Contact createCustomer() {
    Account company = new Account(Name = ACCOUNT_NAME);
    insert company;
    return createPerson(company.Id, 'Ann', 'Example-Alder', EMAIL);
  }

  /**
   * Creates a contact.
   * @param accountId The account, or null
   * @param firstName First name
   * @param lastName Last name
   * @param email Email address
   * @return The contact
   */
  public static Contact createPerson(
    Id accountId,
    String firstName,
    String lastName,
    String email
  ) {
    Contact person = new Contact(
      FirstName = firstName,
      LastName = lastName,
      Email = email,
      AccountId = accountId
    );
    insert person;
    return person;
  }

  /**
   * Creates enough contacts for a bulk test.
   * @return BULK_SIZE new contacts on one account
   */
  public static List<Contact> createManyPeople() {
    Account company = new Account(Name = ACCOUNT_NAME);
    insert company;
    List<Contact> people = new List<Contact>();
    for (Integer i = 0; i < BULK_SIZE; i++) {
      people.add(
        new Contact(
          LastName = 'Bulk Example ' + (1000 + i),
          AccountId = company.Id
        )
      );
    }
    insert people;
    return people;
  }

  /**
   * Creates a case.
   * @param person The contact of the case
   * @return The case, with its number
   */
  public static Case createCase(Contact person) {
    Case record = new Case(
      Subject = 'Example case',
      ContactId = person.Id,
      AccountId = person.AccountId
    );
    insert record;
    return [SELECT Id, CaseNumber FROM Case WHERE Id = :record.Id];
  }

  /**
   * Builds a complaint without saving it.
   * @param person The customer
   * @param acknowledgementIn Days until the acknowledgement is due; negative for the past
   * @param finalIn Days until the final response is due; negative for the past
   * @return The complaint
   */
  public static CH_Complaint__c buildComplaint(
    Contact person,
    Integer acknowledgementIn,
    Integer finalIn
  ) {
    return new CH_Complaint__c(
      Contact__c = person.Id,
      Account__c = person.AccountId,
      Category__c = 'Delivery',
      Channel__c = 'Email',
      Status__c = 'New',
      Received_Date__c = Date.today().addDays(-40),
      What_Happened__c = HAPPENED,
      Desired_Outcome__c = OUTCOME,
      Acknowledgement_Due_Date__c = Date.today().addDays(acknowledgementIn),
      Final_Response_Due_Date__c = Date.today().addDays(finalIn)
    );
  }

  /**
   * Creates a complaint.
   * @param person The customer
   * @param acknowledgementIn Days until the acknowledgement is due; negative for the past
   * @param finalIn Days until the final response is due; negative for the past
   * @return The complaint, with its number
   */
  public static CH_Complaint__c createComplaint(
    Contact person,
    Integer acknowledgementIn,
    Integer finalIn
  ) {
    CH_Complaint__c record = buildComplaint(person, acknowledgementIn, finalIn);
    insert record;
    return [SELECT Id, Name FROM CH_Complaint__c WHERE Id = :record.Id];
  }

  /**
   * Creates one complaint for each contact.
   * @param people The customers
   * @return The complaints
   */
  public static List<CH_Complaint__c> createComplaints(List<Contact> people) {
    List<CH_Complaint__c> records = new List<CH_Complaint__c>();
    for (Contact person : people) {
      records.add(buildComplaint(person, -2, 2));
    }
    insert records;
    return records;
  }

  /**
   * Builds a complete request to check a complaint received today.
   * @param customerRef The customer
   * @return The request
   */
  public static CH_CheckComplaint.Request askCheck(String customerRef) {
    CH_CheckComplaint.Request request = new CH_CheckComplaint.Request();
    request.customerRef = customerRef;
    request.category = 'delivery';
    request.channel = 'Email';
    request.receivedDate = String.valueOf(Date.today());
    request.whatHappened = HAPPENED;
    request.desiredOutcome = OUTCOME;
    return request;
  }

  /**
   * Builds the request to log what was checked.
   * @param checked The result of the check
   * @return The request
   */
  public static CH_LogComplaint.Request askLog(
    CH_CheckComplaint.Result checked
  ) {
    CH_LogComplaint.Request request = new CH_LogComplaint.Request();
    request.customerRef = checked.customerId;
    request.caseRef = checked.caseId;
    request.category = checked.checkedCategory;
    request.channel = checked.checkedChannel;
    request.receivedDate = checked.checkedDate;
    request.whatHappened = checked.checkedWhatHappened;
    request.desiredOutcome = checked.checkedOutcome;
    request.needsReview = checked.checkedReview;
    request.confirmedSummary = checked.summary;
    return request;
  }

  /**
   * Builds a request to check a change.
   * @param complaintRef The complaint
   * @param newStatus The status, or null
   * @param note The note, or null
   * @param flag yes, or null
   * @return The request
   */
  public static CH_CheckUpdate.Request askUpdate(
    String complaintRef,
    String newStatus,
    String note,
    String flag
  ) {
    CH_CheckUpdate.Request request = new CH_CheckUpdate.Request();
    request.complaintRef = complaintRef;
    request.newStatus = newStatus;
    request.note = note;
    request.flagForReview = flag;
    return request;
  }

  /**
   * Builds the request to save a checked change.
   * @param checked The result of the check
   * @return The request
   */
  public static CH_SaveUpdate.Request askSaveUpdate(
    CH_CheckUpdate.Result checked
  ) {
    CH_SaveUpdate.Request request = new CH_SaveUpdate.Request();
    request.complaintRef = checked.complaintId;
    request.newStatus = checked.checkedStatus;
    request.note = checked.checkedNote;
    request.flagForReview = checked.checkedFlag;
    request.confirmedSummary = checked.summary;
    return request;
  }

  /**
   * Builds a request for a draft.
   * @param complaintRef The complaint
   * @param kind acknowledgement or response
   * @param decision The decision, or null
   * @param isApproved yes, or null
   * @return The request
   */
  public static CH_PrepareDraft.Request askDraft(
    String complaintRef,
    String kind,
    String decision,
    String isApproved
  ) {
    CH_PrepareDraft.Request request = new CH_PrepareDraft.Request();
    request.complaintRef = complaintRef;
    request.kind = kind;
    request.decision = decision;
    request.isDecisionApproved = isApproved;
    return request;
  }

  /**
   * Builds the request to save a draft.
   * @param shown The draft the user saw
   * @return The request
   */
  public static CH_SaveDraft.Request askSaveDraft(
    CH_PrepareDraft.Result shown
  ) {
    CH_SaveDraft.Request request = new CH_SaveDraft.Request();
    request.complaintRef = shown.complaintId;
    request.kind = shown.checkedKind;
    request.decision = shown.checkedDecision;
    request.isDecisionApproved = shown.checkedApproval;
    request.confirmedDraft = shown.draft;
    return request;
  }

  private static User insertUser(
    Id profileId,
    String lastName,
    String permissionSetName
  ) {
    User person = new User(
      Alias = 'chtest',
      LastName = lastName,
      Email = 'service@example.com',
      Username = 'ch.' +
        UserInfo.getOrganizationId() +
        '.' +
        lastName.deleteWhitespace().toLowerCase() +
        '@service.example.com',
      ProfileId = profileId,
      TimeZoneSidKey = 'GMT',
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
}
