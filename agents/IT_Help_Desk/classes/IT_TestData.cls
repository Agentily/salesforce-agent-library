/** Builds test data for the IT_Help_Desk tests. */
@IsTest
public with sharing class IT_TestData {
  public static final String STEP_ONE = 'Turn the device off.';
  // Longer than 255 characters, to prove that steps are not cut.
  public static final String STEP_TWO = 'Wait. '.repeat(60).trim();
  public static final String SUMMARY = 'Laptop will not start';
  public static final String SYSTEM_NAME = 'Example CRM';

  /** Replaces the org's answers and settings with known ones. */
  public static void useConfig(String queueName) {
    IT_Config.answers = new List<IT_Answer__mdt>{
      new IT_Answer__mdt(
        DeveloperName = 'Power',
        Topic__c = 'No power',
        Symptoms__c = 'will not start',
        Steps__c = STEP_ONE + '\r\n\r\n' + STEP_TWO,
        Active__c = true
      ),
      new IT_Answer__mdt(
        DeveloperName = 'No_Steps',
        Topic__c = 'Empty answer',
        Active__c = true
      )
    };
    IT_Config.setting = new IT_Setting__mdt(
      IT_Contact__c = 'it@example.com',
      Security_Contact__c = 'security@example.com',
      Queue_API_Name__c = queueName
    );
  }

  /** A valid problem ticket. */
  public static IT_TicketRequest buildProblem(String summary) {
    IT_TicketRequest request = new IT_TicketRequest();
    request.ticketType = IT_TicketRules.PROBLEM;
    request.summary = summary;
    request.tried = 'Restarted twice';
    request.impact = 'Cannot work';
    return request;
  }

  /** A valid access request. */
  public static IT_TicketRequest buildAccess(Date neededBy) {
    IT_TicketRequest request = new IT_TicketRequest();
    request.ticketType = IT_TicketRules.ACCESS;
    request.summary = SYSTEM_NAME;
    request.reason = 'Joining the renewals project';
    request.neededBy = IT_TicketRules.toIsoDate(neededBy);
    return request;
  }

  /** A valid security incident. */
  public static IT_TicketRequest buildIncident() {
    IT_TicketRequest request = new IT_TicketRequest();
    request.ticketType = IT_TicketRules.INCIDENT;
    request.summary = 'Opened a link in a suspicious email';
    return request;
  }

  /** Inserts an employee, with the permission set only if asked. */
  public static User createEmployee(String name, Boolean hasAccess) {
    String username =
      name +
      Crypto.getRandomInteger() +
      '@ithelpdesk.example.com';
    User employee = new User(
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name = 'Minimum Access - Salesforce'
      ]
      .Id,
      Username = username,
      Email = username,
      Alias = name.left(8),
      LastName = 'Test ' + name,
      TimeZoneSidKey = 'Europe/London',
      LocaleSidKey = 'en_GB',
      LanguageLocaleKey = 'en_US',
      EmailEncodingKey = 'UTF-8'
    );
    System.runAs(new User(Id = UserInfo.getUserId())) {
      insert employee;
      if (hasAccess) {
        insert new PermissionSetAssignment(
          AssigneeId = employee.Id,
          PermissionSetId = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'IT_Help_Desk_Access'
          ]
          .Id
        );
      }
    }
    return employee;
  }

  /** Inserts a case queue. */
  public static Group createQueue(String developerName) {
    Group queue = new Group(
      Type = 'Queue',
      Name = developerName,
      DeveloperName = developerName
    );
    System.runAs(new User(Id = UserInfo.getUserId())) {
      insert queue;
      insert new QueueSobject(QueueId = queue.Id, SobjectType = 'Case');
    }
    return queue;
  }
}
