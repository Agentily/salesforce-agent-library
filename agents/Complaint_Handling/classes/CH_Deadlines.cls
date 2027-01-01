/**
 * Works out due dates from the company's Complaint Setting record. The days are
 * a company choice. Nothing here knows about legal deadlines.
 */
public with sharing class CH_Deadlines {
  private static final String SETTING_NAME = 'Default';
  private static final Integer MAX_DAYS = 365;

  @TestVisible
  private static CH_Complaint_Setting__mdt setting;

  /** The dates for one complaint. */
  public class DueDates {
    public Date acknowledgement;
    public Date finalResponse;
  }

  /**
   * Reads the settings.
   * @return The Default record
   * @throws CH_TextRules.ComplaintException if it is missing or its days make no sense
   */
  public static CH_Complaint_Setting__mdt getSetting() {
    CH_Complaint_Setting__mdt current = setting ??
      CH_Complaint_Setting__mdt.getInstance(SETTING_NAME);
    if (
      current == null ||
      !isBetween(current.Acknowledgement_Days__c, 1, MAX_DAYS) ||
      !isBetween(
        current.Final_Response_Days__c,
        current.Acknowledgement_Days__c,
        MAX_DAYS
      ) ||
      !isBetween(current.Soon_Due_Days__c, 0, MAX_DAYS)
    ) {
      throw new CH_TextRules.ComplaintException(
        'The deadline settings for complaints are missing or not valid. Ask your Salesforce administrator to check the Default record of Complaint Setting.'
      );
    }
    return current;
  }

  /**
   * Works out both due dates.
   * @param received Day the complaint was received
   * @return The dates, counted from the next day
   */
  public static DueDates getDueDates(Date received) {
    CH_Complaint_Setting__mdt current = getSetting();
    DueDates result = new DueDates();
    result.acknowledgement = addDays(
      received,
      current.Acknowledgement_Days__c.intValue(),
      current.Use_Working_Days__c
    );
    result.finalResponse = addDays(
      received,
      current.Final_Response_Days__c.intValue(),
      current.Use_Working_Days__c
    );
    return result;
  }

  /**
   * Says where the due dates of a new complaint come from.
   * @return One sentence, with a clear label on sample values
   */
  public static String describeSource() {
    CH_Complaint_Setting__mdt current = getSetting();
    String days =
      current.Acknowledgement_Days__c.intValue() +
      ' and ' +
      current.Final_Response_Days__c.intValue() +
      (current.Use_Working_Days__c
        ? ' working days, Monday to Friday, public holidays not taken out'
        : ' calendar days');
    return current.Is_Sample__c
      ? 'SAMPLE due dates (' +
        days +
        '). Your company must replace these sample settings with its own rules.'
      : 'Due dates from your company\'s settings (' + days + ').';
  }

  /**
   * Describes one due date.
   * @param label What is due
   * @param due The due date
   * @param sent Day it was sent, or null
   * @return For example "Acknowledgement: overdue by 2 days (was due 5 Mar 2026)"
   */
  public static String describe(String label, Date due, Date sent) {
    if (sent != null) {
      return label +
        ': recorded as sent on ' +
        CH_TextRules.formatDay(sent) +
        ' (was due ' +
        CH_TextRules.formatDay(due) +
        ')';
    }
    Integer daysLeft = Date.today().daysBetween(due);
    if (daysLeft < 0) {
      return label +
        ': OVERDUE by ' +
        countDays(-daysLeft) +
        ' (was due ' +
        CH_TextRules.formatDay(due) +
        ')';
    }
    return label +
      ': due ' +
      CH_TextRules.formatDay(due) +
      (daysLeft == 0 ? ' (today)' : ' (in ' + countDays(daysLeft) + ')');
  }

  /**
   * Moves a date forward.
   * @param start First day, not counted
   * @param days How many days to count
   * @param isWorkingDays Whether to count Monday to Friday only
   * @return The day reached
   */
  public static Date addDays(Date start, Integer days, Boolean isWorkingDays) {
    if (!isWorkingDays) {
      return start.addDays(days);
    }
    Date result = start;
    Integer counted = 0;
    while (counted < days) {
      result = result.addDays(1);
      // 6 January 1900 was a Saturday, so 0 is Saturday and 1 is Sunday.
      Integer weekday = Math.mod(
        Date.newInstance(1900, 1, 6).daysBetween(result),
        7
      );
      if (weekday > 1) {
        counted++;
      }
    }
    return result;
  }

  private static String countDays(Integer days) {
    return days + (days == 1 ? ' day' : ' days');
  }

  private static Boolean isBetween(
    Decimal value,
    Decimal lowest,
    Decimal highest
  ) {
    return value != null && value >= lowest && value <= highest;
  }
}
