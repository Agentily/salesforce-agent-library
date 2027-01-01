/** Test records for the Insurance_Claim_Intake tests. All names are made up. */
@isTest
public with sharing class CI_TestData {
  public static final String POLICY_NUMBER = 'P-1001';
  public static final String OTHER_POLICY_NUMBER = 'P-2002';
  public static final Date TODAY = Date.today();

  /** Uses fixed types of loss, so the tests pass whatever the admin set up. */
  public static void useLossTypes() {
    CI_LossTypes.types = new List<CI_Loss_Type__mdt>{
      new CI_Loss_Type__mdt(
        MasterLabel = 'Theft',
        Documents__c = 'Police reference\r\n\r\nReceipts'
      ),
      new CI_Loss_Type__mdt(MasterLabel = 'Fire')
    };
  }

  /**
   * Creates policyholders.
   * @param amount How many
   * @return The contacts
   */
  public static List<Contact> createContacts(Integer amount) {
    List<Contact> contacts = new List<Contact>();
    for (Integer i = 0; i < amount; i++) {
      contacts.add(
        new Contact(
          LastName = 'Example-' + i,
          Email = 'policyholder' + i + '@example.com'
        )
      );
    }
    insert contacts;
    return contacts;
  }

  /**
   * Builds a policy that started 100 days ago and ends in 100 days.
   * @param contactId Policyholder
   * @param policyNumber Number of the policy
   * @return The unsaved policy
   */
  public static CI_Policy__c buildPolicy(Id contactId, String policyNumber) {
    return new CI_Policy__c(
      Name = policyNumber,
      Contact__c = contactId,
      Policy_Type__c = 'Home',
      Insured_Item__c = 'Example flat',
      Start_Date__c = TODAY.addDays(-100),
      End_Date__c = TODAY.addDays(100)
    );
  }

  /**
   * Builds a complete report of a theft yesterday.
   * @param contactId Policyholder
   * @return The request
   */
  public static CI_CheckClaim.Request buildCheck(Id contactId) {
    CI_CheckClaim.Request request = new CI_CheckClaim.Request();
    request.contactId = contactId;
    request.policyNumber = POLICY_NUMBER;
    request.lossType = 'theft';
    request.lossDate = String.valueOf(TODAY.addDays(-1));
    request.lossPlace = 'Example Street';
    request.whatHappened = 'My bicycle was taken from the shed.';
    request.someoneHurt = 'no';
    request.inDanger = '';
    request.outsideReference = '';
    return request;
  }

  /**
   * Checks one report.
   * @param request The report
   * @return The result
   */
  public static CI_CheckClaim.Result check(CI_CheckClaim.Request request) {
    return CI_CheckClaim.execute(new List<CI_CheckClaim.Request>{ request })[0];
  }

  /**
   * Builds the save for a report and the text the customer agreed to.
   * @param request The report
   * @param confirmedSummary The text
   * @return The request
   */
  public static CI_OpenClaim.Request buildOpen(
    CI_CheckClaim.Request request,
    String confirmedSummary
  ) {
    CI_OpenClaim.Request opening = new CI_OpenClaim.Request();
    opening.contactId = request.contactId;
    opening.policyNumber = request.policyNumber;
    opening.lossType = request.lossType;
    opening.lossDate = request.lossDate;
    opening.lossPlace = request.lossPlace;
    opening.whatHappened = request.whatHappened;
    opening.someoneHurt = request.someoneHurt;
    opening.inDanger = request.inDanger;
    opening.outsideReference = request.outsideReference;
    opening.confirmedSummary = confirmedSummary;
    return opening;
  }

  /**
   * Checks a report and opens it with the text that was shown.
   * @param request The report
   * @return The result of opening it
   */
  public static CI_OpenClaim.Result open(CI_CheckClaim.Request request) {
    return CI_OpenClaim.execute(
      new List<CI_OpenClaim.Request>{
        buildOpen(request, check(request).summary)
      }
    )[0];
  }

  /**
   * Shows a contact's insurance.
   * @param contactId The contact
   * @return The result
   */
  public static CI_GetMyInsurance.Result getInsurance(String contactId) {
    CI_GetMyInsurance.Request request = new CI_GetMyInsurance.Request();
    request.contactId = contactId;
    return CI_GetMyInsurance.execute(
      new List<CI_GetMyInsurance.Request>{ request }
    )[0];
  }

  /**
   * Creates a user who has almost no access.
   * @param permissionSetName Permission set to assign, or null for none
   * @return A user with minimum access
   */
  public static User createUser(String permissionSetName) {
    User person = new User(
      Alias = 'citest',
      LastName = 'Example',
      Email = 'agent@example.com',
      Username = 'ci.' +
        UserInfo.getOrganizationId() +
        '.' +
        Datetime.now().getTime() +
        '@example.com',
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name IN ('Minimum Access - Salesforce', 'Standard User')
        ORDER BY Name
        LIMIT 1
      ]
      .Id,
      TimeZoneSidKey = UserInfo.getTimeZone().getID(),
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US'
    );
    // Users and records can't be created in one transaction, except this way.
    System.runAs(new User(Id = UserInfo.getUserId())) {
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
    }
    return person;
  }
}
