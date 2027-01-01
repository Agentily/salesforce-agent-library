/** Test data for the Website_Lead_Concierge tests. */
@IsTest
public class WL_TestData {
  public static final String ZONE = 'America/New_York';
  public static final String CONSENT = 'You agree that we contact you.';
  public static final String FREE_DAY = '2031-01-07';

  /**
   * Sets every setting, and fixes the time to Monday 6 January 2031, 08:00 in New York.
   */
  public static void configure() {
    WL_Rules.setting = new WL_Setting__mdt(
      Consent_Text__c = CONSENT,
      Lead_Source__c = 'Web',
      Lead_Owner__c = UserInfo.getUserName(),
      Max_Leads_Per_Day__c = 500,
      Max_Meetings_Per_Day__c = 500,
      Calendar_Owner__c = UserInfo.getUserName(),
      Time_Zone__c = ZONE,
      Open_Time__c = '09:00',
      Close_Time__c = '17:00',
      Working_Days__c = 'Mon,Tue,Wed,Thu,Fri',
      Slot_Minutes__c = 30,
      Min_Notice_Hours__c = 2,
      Max_Days_Ahead__c = 30
    );
    WL_Rules.fixedNow = Datetime.newInstanceGmt(2031, 1, 6, 13, 0, 0);
  }

  /**
   * Builds a save request.
   * @param email Email address
   * @return A valid, confirmed set of details
   */
  public static WL_SaveLead.Request buildSaveRequest(String email) {
    WL_SaveLead.Request request = new WL_SaveLead.Request();
    request.fullName = 'Test van Visitor';
    request.company = 'Example & Co. (Test)';
    request.email = email;
    request.need = 'Planning <b>visits</b>';
    request.companySize = 'about 40';
    request.timing = 'None';
    request.consentShown = CONSENT;
    return request;
  }

  /**
   * Saves one lead.
   * @param request Details to save
   * @return Result of the save
   */
  public static WL_SaveLead.Result saveLead(WL_SaveLead.Request request) {
    return WL_SaveLead.execute(new List<WL_SaveLead.Request>{ request })[0];
  }

  /**
   * Saves one lead and its enquiry.
   * @param email Email address
   * @return Booking key of a newly saved enquiry
   */
  public static String createEnquiry(String email) {
    return saveLead(buildSaveRequest(email)).bookingKey;
  }

  /**
   * Inserts enquiries without leads.
   * @param enquiryCount How many enquiries to insert without leads
   * @return Their booking keys
   */
  public static List<String> createEnquiries(Integer enquiryCount) {
    List<WL_Enquiry__c> enquiries = new List<WL_Enquiry__c>();
    List<String> bookingKeys = new List<String>();
    for (Integer i = 0; i < enquiryCount; i++) {
      bookingKeys.add('key' + i);
      enquiries.add(new WL_Enquiry__c(Booking_Key__c = 'key' + i));
    }
    insert enquiries;
    return bookingKeys;
  }

  /**
   * Blocks half an hour on the calendar.
   * @param startAt Start of a busy half hour on the calendar
   * @return The saved event
   */
  public static Event createBusyTime(Datetime startAt) {
    Event busyTime = new Event(
      Subject = 'Secret board meeting',
      OwnerId = UserInfo.getUserId(),
      StartDateTime = startAt,
      EndDateTime = startAt.addMinutes(30),
      ShowAs = 'Busy'
    );
    insert busyTime;
    return busyTime;
  }

  /**
   * Creates a user without record access.
   * @return A user with no access to any record the agent works with
   */
  public static User createMinimalUser() {
    User minimalUser = new User(
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name = 'Minimum Access - Salesforce'
      ]
      .Id,
      LastName = 'Agent Test',
      Alias = 'wltest',
      Email = 'wltest@example.com',
      Username = 'wl.' + Crypto.getRandomLong() + '@example.com',
      TimeZoneSidKey = 'GMT',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US'
    );
    insert minimalUser;
    return minimalUser;
  }
}
