/**
 * Builds the users and records for the PR_ tests. Use it inside System.runAs,
 * so the seller owns the records and the tests do not depend on org sharing.
 */
@IsTest
public with sharing class PR_TestData {
  public static final String COMPANY = 'Sample Prospect Ltd';
  public static final String ACCESS = 'Prospect_Research_Access';
  /** The user running the tests, before any System.runAs. */
  private static final Id TEST_RUNNER_ID = UserInfo.getUserId();

  /**
   * Creates a user.
   * @param profileName Profile of the new user
   * @param hasAccess Whether to assign the agent's permission set
   * @return The inserted user
   */
  public static User createUser(String profileName, Boolean hasAccess) {
    String userName = 'pr' + Crypto.getRandomLong() + '@prospect.example.com';
    User newUser = new User(
      ProfileId = [SELECT Id FROM Profile WHERE Name = :profileName]
      .Id,
      Username = userName,
      Email = userName,
      Alias = 'prtest',
      FirstName = 'Sam',
      LastName = 'Seller',
      TimeZoneSidKey = 'Europe/London',
      LocaleSidKey = 'en_GB',
      LanguageLocaleKey = 'en_US',
      EmailEncodingKey = 'UTF-8'
    );
    System.runAs(new User(Id = UserInfo.getUserId())) {
      insert newUser;
      if (hasAccess) {
        insert new PermissionSetAssignment(
          AssigneeId = newUser.Id,
          PermissionSetId = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = :ACCESS
          ]
          .Id
        );
      }
    }
    return newUser;
  }

  /**
   * Creates a seller.
   * @return A sales user who may use the agent
   */
  public static User createSeller() {
    return createUser('Standard User', true);
  }

  /**
   * Creates an account.
   * @return An inserted account with a full profile
   */
  public static Account createAccount() {
    Account company = new Account(
      Name = COMPANY,
      Industry = 'Energy',
      Website = 'https://prospect.example.com',
      NumberOfEmployees = 120
    );
    insert company;
    return company;
  }

  /**
   * Prepares a contact.
   * @param accountId Account of the contact
   * @param lastName Last name. The first name is always Dana
   * @return A contact that is not inserted yet, without opt-outs
   */
  public static Contact buildContact(Id accountId, String lastName) {
    return new Contact(
      AccountId = accountId,
      FirstName = 'Dana',
      LastName = lastName,
      Title = 'Operations Lead',
      Email = lastName.toLowerCase() + '@prospect.example.com'
    );
  }

  /**
   * Inserts contacts for the current user. The user running the tests does the
   * insert, because automation in the org may need more access than a seller has.
   * @param people Contacts to insert
   */
  public static void insertContacts(List<Contact> people) {
    for (Contact person : people) {
      person.OwnerId = UserInfo.getUserId();
    }
    System.runAs(new User(Id = TEST_RUNNER_ID)) {
      insert people;
    }
  }

  /**
   * Creates a contact.
   * @param accountId Account of the contact
   * @return An inserted contact without opt-outs
   */
  public static Contact createContact(Id accountId) {
    Contact person = buildContact(accountId, 'Testcontact');
    insertContacts(new List<Contact>{ person });
    return person;
  }

  /**
   * Prepares a lead.
   * @param lastName Last name. The first name is always Lee
   * @return A lead that is not inserted yet
   */
  public static Lead buildLead(String lastName) {
    return new Lead(
      FirstName = 'Lee',
      LastName = lastName,
      Company = 'Sample Lead Co',
      LeadSource = 'Web',
      Status = 'Open - Not Contacted'
    );
  }

  /**
   * Prepares an opportunity.
   * @param accountId Account of the opportunity
   * @param name Name of the opportunity
   * @param stage Stage name
   * @param daysFromToday Close date, counted from today
   * @return An opportunity that is not inserted yet
   */
  public static Opportunity buildDeal(
    Id accountId,
    String name,
    String stage,
    Integer daysFromToday
  ) {
    return new Opportunity(
      AccountId = accountId,
      Name = name,
      StageName = stage,
      CloseDate = Date.today().addDays(daysFromToday),
      Amount = 1500
    );
  }

  /**
   * Creates an open case.
   * @param accountId Account of the case
   * @param subject Subject of the case
   * @return An inserted open case
   */
  public static Case createCase(Id accountId, String subject) {
    Case openCase = new Case(
      AccountId = accountId,
      Subject = subject,
      Status = 'New',
      Priority = 'High'
    );
    insert openCase;
    return [SELECT CaseNumber FROM Case WHERE Id = :openCase.Id];
  }
}
