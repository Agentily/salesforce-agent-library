/** Creates the records and users used by the Proactive_Service_Outreach tests. */
@IsTest
public with sharing class PO_TestData {
  public static final Integer BULK_SIZE = 251;
  public static final String ISSUE_TITLE = 'Example portal sign-in fault';
  public static final String KEYWORD = 'sign-in';
  public static final String SUBJECT = 'Example service update';
  public static final String WORDING = 'Some customers can not sign in to the example portal. We are working on it.\nPlease call us if you need help.';
  public static final String SECRET = 'Internal only: the vendor broke the certificate';
  public static final String ACCESS = 'PO_Service_Outreach_Access';
  /** The user who started the tests. Set when a test first uses this class. */
  private static final Id STARTER_ID = UserInfo.getUserId();
  private static final String RUNNER_NAME = 'Outreach Runner Example';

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
   * Creates a service rep with minimum access.
   * @param permissionSetName Permission set to assign, or null for none
   * @return The user
   */
  public static User createRep(String permissionSetName) {
    User rep;
    // Users and records can't be created in one transaction, except this way.
    System.runAs(new User(Id = UserInfo.getUserId())) {
      Id profileId = [
        SELECT Id
        FROM Profile
        WHERE Name IN ('Minimum Access - Salesforce', 'Standard User')
        ORDER BY Name
        LIMIT 1
      ]
      .Id;
      rep = insertUser(profileId, 'Rep Example', permissionSetName);
    }
    return rep;
  }

  private static User insertUser(
    Id profileId,
    String lastName,
    String permissionSetName
  ) {
    User person = new User(
      Alias = 'potest',
      LastName = lastName,
      Email = 'rep@example.com',
      Username = 'po.' +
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

  /**
   * Creates an active issue with approved wording, a product and a keyword. It
   * started yesterday and has not ended.
   * @return The issue
   */
  public static PO_Service_Issue__c createIssue() {
    Product2 product = new Product2(Name = 'Example Portal', IsActive = true);
    insert product;
    PO_Service_Issue__c issue = new PO_Service_Issue__c(
      Name = ISSUE_TITLE,
      Status__c = 'Active',
      Internal_Summary__c = SECRET,
      Customer_Subject__c = SUBJECT,
      Customer_Wording__c = WORDING,
      Wording_Approved__c = true,
      Product__c = product.Id,
      Keyword__c = KEYWORD,
      Start__c = Datetime.now().addDays(-1)
    );
    insert issue;
    return issue;
  }

  /**
   * Creates contacts of one account, each with an email address.
   * @param lastNames One contact is created for each name
   * @return The contacts
   */
  public static List<Contact> createContacts(List<String> lastNames) {
    Account customer = new Account(Name = 'Alder Example Ltd');
    insert customer;
    List<Contact> people = new List<Contact>();
    for (String lastName : lastNames) {
      people.add(
        new Contact(
          LastName = lastName,
          AccountId = customer.Id,
          Email = lastName.deleteWhitespace().toLowerCase() + '@example.com'
        )
      );
    }
    // As the starter, so that triggers an org has on contacts can run.
    System.runAs(new User(Id = STARTER_ID)) {
      // Duplicate rules of the org must not stop the many similar contacts.
      Database.DMLOptions options = new Database.DMLOptions();
      options.DuplicateRuleHeader.allowSave = true;
      options.OptAllOrNone = true;
      Database.insert(people, options);
    }
    return people;
  }

  /**
   * Changes contacts.
   * @param people Contacts with the fields to change
   */
  public static void updateContacts(List<Contact> people) {
    System.runAs(new User(Id = STARTER_ID)) {
      update people;
    }
  }

  /**
   * Records that a contact opted out of email, or in again.
   * @param person The contact
   * @param isOptedOut True for opted out
   */
  public static void setOptOut(Contact person, Boolean isOptedOut) {
    updateContacts(
      new List<Contact>{
        new Contact(Id = person.Id, HasOptedOutOfEmail = isOptedOut)
      }
    );
  }

  /**
   * Creates one contact with an email address.
   * @param lastName The name
   * @return The contact
   */
  public static Contact createContact(String lastName) {
    return createContacts(new List<String>{ lastName })[0];
  }

  /**
   * Creates open cases that match the issue by keyword.
   * @param people One case is created for each contact
   * @return The cases
   */
  public static List<Case> createKeywordCases(List<Contact> people) {
    List<Case> cases = new List<Case>();
    for (Contact person : people) {
      cases.add(
        new Case(Subject = 'Example Sign-In problem', ContactId = person.Id)
      );
    }
    insert cases;
    return cases;
  }

  /**
   * Creates enough matching customers for bulk and paging tests.
   * @param quantity Number of customers, named "Bulk 1000" and up
   * @return The contacts, each with a matching case
   */
  public static List<Contact> createMatchingCustomers(Integer quantity) {
    List<String> names = new List<String>();
    for (Integer i = 0; i < quantity; i++) {
      names.add('Bulk ' + (1000 + i));
    }
    List<Contact> people = createContacts(names);
    createKeywordCases(people);
    return people;
  }

  /**
   * Creates an asset of the issue's product.
   * @param issue The issue
   * @param person The contact
   * @return The asset
   */
  public static Asset createAsset(PO_Service_Issue__c issue, Contact person) {
    Asset item = new Asset(
      Name = 'Example licence',
      Product2Id = issue.Product__c,
      ContactId = person.Id,
      AccountId = person.AccountId
    );
    insert item;
    return item;
  }

  /**
   * Lists customers for an issue.
   * @param issueRef Title or Id
   * @param page Page number, or null
   * @return What the action returned
   */
  public static PO_FindCustomers.Result findCustomers(
    String issueRef,
    String page
  ) {
    PO_FindCustomers.Request request = new PO_FindCustomers.Request();
    request.issueRef = issueRef;
    request.page = page;
    return PO_FindCustomers.execute(
      new List<PO_FindCustomers.Request>{ request }
    )[0];
  }

  /**
   * Prepares updates for the test issue.
   * @param customers Who to include
   * @param leaveOut Who to leave out
   * @return What the action returned
   */
  public static PO_PrepareUpdates.Result prepare(
    String customers,
    String leaveOut
  ) {
    PO_PrepareUpdates.Request request = new PO_PrepareUpdates.Request();
    request.issueRef = ISSUE_TITLE;
    request.customers = customers;
    request.leaveOut = leaveOut;
    return PO_PrepareUpdates.execute(
      new List<PO_PrepareUpdates.Request>{ request }
    )[0];
  }

  /**
   * Builds the save that follows a yes.
   * @param shown The batch the user saw
   * @return The request for PO_SaveUpdates
   */
  public static PO_SaveUpdates.Request toSaveRequest(
    PO_PrepareUpdates.Result shown
  ) {
    PO_SaveUpdates.Request request = new PO_SaveUpdates.Request();
    request.issueId = shown.issueId;
    request.contactIds = shown.contactIds;
    request.confirmedProposal = shown.proposal;
    return request;
  }

  /**
   * Saves a batch the user agreed to.
   * @param shown The batch the user saw
   * @return What the action returned
   */
  public static PO_SaveUpdates.Result save(PO_PrepareUpdates.Result shown) {
    return PO_SaveUpdates.execute(
      new List<PO_SaveUpdates.Request>{ toSaveRequest(shown) }
    )[0];
  }

  /**
   * Shows the outreach of an issue.
   * @param issueRef Title or Id
   * @return What the action returned
   */
  public static PO_OutreachStatus.Result getStatus(String issueRef) {
    PO_OutreachStatus.Request request = new PO_OutreachStatus.Request();
    request.issueRef = issueRef;
    return PO_OutreachStatus.execute(
      new List<PO_OutreachStatus.Request>{ request }
    )[0];
  }

  /**
   * Explains an issue.
   * @param issueRef Title or Id
   * @return What the action returned
   */
  public static PO_ExplainIssue.Result explain(String issueRef) {
    PO_ExplainIssue.Request request = new PO_ExplainIssue.Request();
    request.issueRef = issueRef;
    return PO_ExplainIssue.execute(
      new List<PO_ExplainIssue.Request>{ request }
    )[0];
  }

  /**
   * Lists active issues.
   * @param page Page number, or null
   * @return What the action returned
   */
  public static PO_ListIssues.Result listIssues(String page) {
    PO_ListIssues.Request request = new PO_ListIssues.Request();
    request.page = page;
    return PO_ListIssues.execute(new List<PO_ListIssues.Request>{ request })[0];
  }
}
