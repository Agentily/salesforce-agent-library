/**
 * Creates the users and records used by the Partner_Deal_Registration tests.
 * Two partners, each with a contact owned by the agent user.
 */
@IsTest
public with sharing class DR_TestData {
  public static final Integer BULK_SIZE = 251;
  public static final String AGENT_ACCESS = 'DR_Partner_Deal_Registration_Access';
  public static final String CHANNEL_ACCESS = 'DR_Channel_Team';
  public static final String PARTNER = 'Test Partner One';
  public static final String OTHER_PARTNER = 'Test Partner Two';
  public static final String DOMAIN = 'customer.example';
  private static final String AGENT = 'Deal Agent Example';

  /** Fixes the settings. Call it in every test method. */
  public static void useFixedSettings() {
    DR_Rules.setting = new DR_Setting__mdt(
      Protection_Days__c = 60,
      Max_Checks_Per_Day__c = 3,
      Currencies__c = 'USD, EUR',
      Shared_Domains__c = 'freemail.example\nco.example\nbuilder.example'
    );
  }

  /** Creates a minimum-access user with only the packaged agent permissions, and two partners. */
  public static void createAll() {
    User agent = createUser(AGENT, AGENT_ACCESS);
    System.runAs(new User(Id = UserInfo.getUserId())) {
      createPartner(PARTNER, agent.Id, true);
      createPartner(OTHER_PARTNER, agent.Id, true);
    }
  }

  /**
   * Finds the agent user made by createAll().
   * @return The user to pass to System.runAs
   */
  public static User getAgent() {
    return [SELECT Id FROM User WHERE LastName = :AGENT LIMIT 1];
  }

  /**
   * Finds the contact of a partner.
   * @param partnerName Company name
   * @return The contact
   */
  public static Contact getContact(String partnerName) {
    return [
      SELECT Id, AccountId
      FROM Contact
      WHERE Account.Name = :partnerName
      LIMIT 1
    ];
  }

  /**
   * Creates a company and its contact.
   * @param companyName Company name
   * @param ownerId Owner of both
   * @param isActive Whether it is an active partner
   * @return The contact
   */
  public static Contact createPartner(
    String companyName,
    Id ownerId,
    Boolean isActive
  ) {
    Account company = new Account(
      Name = companyName,
      OwnerId = ownerId,
      DR_Active_Partner__c = isActive
    );
    insert company;
    Contact person = new Contact(
      LastName = companyName + ' Contact',
      AccountId = company.Id,
      OwnerId = ownerId
    );
    insert person;
    return person;
  }

  /**
   * Creates a user with minimum access.
   * @param lastName Last name
   * @param permissionSetName Permission set to assign, or null for none
   * @return The user
   */
  public static User createUser(String lastName, String permissionSetName) {
    User person = new User(
      Alias = 'drtest',
      LastName = lastName,
      Email = 'deals@example.com',
      Username = 'dr.' +
        UserInfo.getOrganizationId() +
        '.' +
        lastName.deleteWhitespace().toLowerCase() +
        '@deals.example.com',
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name = 'Minimum Access - Salesforce'
        LIMIT 1
      ]
      .Id,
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
   * Builds a complete deal to check.
   * @param contactId Contact who asks
   * @return A request that passes every check
   */
  public static DR_CheckDeal.Request buildCheck(String contactId) {
    DR_CheckDeal.Request request = new DR_CheckDeal.Request();
    request.contactId = contactId;
    request.customerName = 'Zebulon Fixture Ltd';
    request.customerDomain = 'https://www.Customer.example/about';
    request.productInterest = 'Example Suite';
    request.estimatedValue = '25,000';
    request.currencyCode = 'eur';
    request.expectedCloseDate = String.valueOf(Date.today().addDays(30));
    request.description = 'They want to replace an old system.';
    return request;
  }

  /**
   * Turns a checked deal into the request the script sends after a yes.
   * @param check Deal that was checked
   * @param summary Text that was shown
   * @return The request
   */
  public static DR_SubmitDeal.Request buildSubmit(
    DR_CheckDeal.Request check,
    String summary
  ) {
    DR_SubmitDeal.Request request = new DR_SubmitDeal.Request();
    request.contactId = check.contactId;
    request.customerName = check.customerName;
    request.customerDomain = check.customerDomain;
    request.productInterest = check.productInterest;
    request.estimatedValue = check.estimatedValue;
    request.currencyCode = check.currencyCode;
    request.expectedCloseDate = check.expectedCloseDate;
    request.description = check.description;
    request.confirmedSummary = summary;
    return request;
  }

  /**
   * Checks one deal.
   * @param request Deal
   * @return Its result
   */
  public static DR_CheckDeal.Result check(DR_CheckDeal.Request request) {
    return DR_CheckDeal.execute(new List<DR_CheckDeal.Request>{ request })[0];
  }

  /**
   * Submits one deal.
   * @param request Confirmed deal
   * @return Its result
   */
  public static DR_SubmitDeal.Result submit(DR_SubmitDeal.Request request) {
    return DR_SubmitDeal.execute(new List<DR_SubmitDeal.Request>{ request })[0];
  }

  /**
   * Shows registrations to one contact.
   * @param contactId Contact who asks
   * @param search What they look for
   * @return The result
   */
  public static DR_MyRegistrations.Result showMine(
    String contactId,
    String search
  ) {
    DR_MyRegistrations.Request request = new DR_MyRegistrations.Request();
    request.contactId = contactId;
    request.search = search;
    return DR_MyRegistrations.execute(
      new List<DR_MyRegistrations.Request>{ request }
    )[0];
  }

  /**
   * Saves a registration directly.
   * @param partnerName Partner that owns it
   * @param domain Customer domain
   * @param status Status
   * @return The saved registration, with its reference
   */
  public static DR_Deal_Registration__c createRegistration(
    String partnerName,
    String domain,
    String status
  ) {
    Contact person = getContact(partnerName);
    DR_Deal_Registration__c registration = new DR_Deal_Registration__c(
      OwnerId = getAgent().Id,
      Partner_Account__c = person.AccountId,
      Partner_Contact__c = person.Id,
      Customer_Name__c = 'Customer of ' + domain,
      Customer_Key__c = 'customer of ' + domain,
      Customer_Domain__c = domain,
      Status__c = status
    );
    insert registration;
    return getRegistration(registration.Id);
  }

  /**
   * Reads everything about a registration, including what the agent user can't see.
   * @param registrationId Its Id
   * @return The registration
   */
  public static DR_Deal_Registration__c getRegistration(Id registrationId) {
    return [
      SELECT
        Name,
        OwnerId,
        Status__c,
        Partner_Account__c,
        Customer_Domain__c,
        Customer_Key__c,
        Estimated_Value__c,
        Currency_Code__c,
        Expiry_Date__c,
        Channel_Review_Note__c
      FROM DR_Deal_Registration__c
      WHERE Id = :registrationId
      LIMIT 1
    ];
  }
}
