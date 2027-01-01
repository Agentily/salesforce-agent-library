/** Test data for the Public_Service_Requests tests. */
@IsTest
public class PS_TestData {
  public static final Integer BULK_SIZE = 251;
  public static final String WRONG_CODE = '0000-0000-0000-0000';

  /** Sets every setting and three request types, so tests do not depend on the org. */
  public static void configure() {
    PS_Rules.setting = new PS_Setting__mdt(
      Emergency_Text__c = 'Contact your local emergency services now.',
      Danger_Words__c = 'gas + smell\r\non fire\n\n + \n',
      Other_Contact_Text__c = 'Use our contact page.',
      Contact_Use_Text__c = 'Used only for this request.',
      Case_Owner__c = UserInfo.getUserName(),
      Case_Origin__c = 'Web',
      Max_Requests_Per_Day__c = 5000,
      Max_Requests_Per_Conversation__c = 3,
      Max_Failed_Checks__c = 3,
      Pause_Minutes__c = 30
    );
    PS_RequestTypes.activeTypes = new List<PS_Request_Type__mdt>{
      new PS_Request_Type__mdt(
        DeveloperName = 'Pothole',
        MasterLabel = 'Pothole',
        Covers__c = 'Holes in a road',
        Location_Question__c = 'Where is it?',
        Detail_1_Label__c = 'Size',
        Detail_1_Question__c = 'How big is it?',
        Target_Working_Days__c = 10,
        Mention_Duplicates__c = true
      ),
      new PS_Request_Type__mdt(
        DeveloperName = 'Missed_Bin',
        MasterLabel = 'Missed bin',
        Location_Question__c = 'Which address?',
        Detail_1_Label__c = 'Bin type',
        Detail_2_Label__c = 'Collection day',
        Detail_2_Question__c = 'Which day?',
        Target_Working_Days__c = 1,
        Is_Sample__c = true
      ),
      new PS_Request_Type__mdt(
        DeveloperName = 'Website_Problem',
        MasterLabel = 'Website problem'
      )
    };
  }

  /**
   * Builds a complete pothole report without contact details.
   * @param location Where it is
   * @return Input for the check
   */
  public static PS_CheckRequest.Request buildPothole(String location) {
    PS_CheckRequest.Request request = new PS_CheckRequest.Request();
    request.typeName = 'pothole';
    request.location = location;
    request.problem = 'Deep hole <b>in</b> the road';
    request.detail1 = 'about 30 cm';
    request.reporterName = 'None';
    request.mentionsPerson = false;
    return request;
  }

  /**
   * Runs one check.
   * @param request Input
   * @return Result of the check
   */
  public static PS_CheckRequest.Result check(PS_CheckRequest.Request request) {
    return PS_CheckRequest.execute(
      new List<PS_CheckRequest.Request>{ request }
    )[0];
  }

  /**
   * Saves one draft without a messaging session.
   * @param draft Draft from a check
   * @return Result of the save
   */
  public static PS_OpenRequest.Result open(String draft) {
    PS_OpenRequest.Request request = new PS_OpenRequest.Request();
    request.draft = draft;
    return PS_OpenRequest.execute(
      new List<PS_OpenRequest.Request>{ request }
    )[0];
  }

  /**
   * Checks and saves one pothole report.
   * @param location Where it is
   * @return The message with the reference and the tracking code
   */
  public static String openPothole(String location) {
    return open(check(buildPothole(location)).draft).message;
  }

  /**
   * Reads one line of the saved message.
   * @param message Message of a save
   * @param label Reference or Tracking code
   * @return The value after the label
   */
  public static String readLine(String message, String label) {
    return message.substringAfter(label + ': ').substringBefore('\n');
  }

  /**
   * Looks up one status without a messaging session.
   * @param reference Reference as typed
   * @param trackingCode Code as typed
   * @return Result of the lookup
   */
  public static PS_GetStatus.Result lookUp(
    String reference,
    String trackingCode
  ) {
    PS_GetStatus.Request request = new PS_GetStatus.Request();
    request.reference = reference;
    request.trackingCode = trackingCode;
    return PS_GetStatus.execute(new List<PS_GetStatus.Request>{ request })[0];
  }

  /**
   * Makes a messaging session Id that no record has.
   * @return A well-formed Id
   */
  public static String buildSessionId() {
    return MessagingSession.SObjectType.getDescribe(
          SObjectDescribeOptions.DEFERRED
        )
        .getKeyPrefix() + '000000000001AAA';
  }

  /**
   * Creates a user who has only this agent's permission set.
   * @return A user with no access to cases
   */
  public static User createAgentUser() {
    User agentUser = new User(
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name = 'Minimum Access - Salesforce'
      ]
      .Id,
      LastName = 'Agent Test',
      Alias = 'pstest',
      Email = 'pstest@example.com',
      Username = 'ps.' + Crypto.getRandomLong() + '@example.com',
      TimeZoneSidKey = 'GMT',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US'
    );
    insert agentUser;
    insert new PermissionSetAssignment(
      AssigneeId = agentUser.Id,
      PermissionSetId = [
        SELECT Id
        FROM PermissionSet
        WHERE Name = 'Public_Service_Requests_Access'
      ]
      .Id
    );
    return agentUser;
  }
}
