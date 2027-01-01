/**
 * Settings, limits and input checks shared by the Website_Lead_Concierge actions.
 * Everything a visitor types passes through here before it is shown or saved.
 */
public with sharing class WL_Rules {
  private static final Integer MAX_NAME = 80;
  private static final Integer MAX_COMPANY = 120;
  private static final Integer MAX_EMAIL = 80;
  private static final Integer MAX_NEED = 300;
  private static final Integer MAX_SHORT_NOTE = 80;
  private static final String NAME_PATTERN = '[\\p{L}\\p{M}][\\p{L}\\p{M}\'’., \\-]*';
  private static final String COMPANY_PATTERN = '[\\p{L}\\p{M}\\p{N}][\\p{L}\\p{M}\\p{N}&\'’.,()/+!# \\-]*';
  private static final String EMAIL_PATTERN = '[a-z0-9_%+\\-][a-z0-9._%+\\-]*@([a-z0-9]([a-z0-9\\-]*[a-z0-9])?\\.)+[a-z]{2,24}';

  /** The message is safe to show the visitor. */
  public class VisitorException extends Exception {
  }

  /** The message is for the administrator, never for the visitor. */
  public class SetupException extends Exception {
  }

  /** What a visitor told the agent. */
  public class Details {
    public String fullName;
    public String company;
    public String email;
    public String need;
    public String companySize;
    public String timing;

    /**
     * Lists the details, one per line.
     * @return Exactly what the visitor is asked to agree to, and what is saved
     */
    public String summarize() {
      List<String> lines = new List<String>{
        'Name: ' + fullName,
        'Company: ' + company,
        'Email: ' + email
      };
      if (String.isNotBlank(need)) {
        lines.add('Need: ' + need);
      }
      if (String.isNotBlank(companySize)) {
        lines.add('Company size: ' + companySize);
      }
      if (String.isNotBlank(timing)) {
        lines.add('Timing: ' + timing);
      }
      return String.join(lines, '\n');
    }
  }

  @TestVisible
  private static Datetime fixedNow;

  /** The Default setting, read once per transaction. */
  public static WL_Setting__mdt setting {
    get {
      if (setting == null) {
        setting = WL_SystemAccess.getSetting();
      }
      return setting;
    }
    set;
  }

  /**
   * Gets the current time.
   * @return The current time, or the time a test has fixed
   */
  public static Datetime getNow() {
    return fixedNow ?? Datetime.now();
  }

  /**
   * Gets the consent wording.
   * @return The consent wording to show the visitor
   * @throws SetupException when it is blank, so no details are collected without it
   */
  public static String getConsentText() {
    if (String.isBlank(setting.Consent_Text__c)) {
      throw new SetupException('Set the Consent Text in the Default setting.');
    }
    return setting.Consent_Text__c.trim();
  }

  /**
   * Compares consent wording, ignoring line breaks and spacing.
   * @param consentShown Wording the visitor agreed to
   * @return Whether it is still the current wording
   */
  public static Boolean isCurrentConsent(String consentShown) {
    return tidy(consentShown) == tidy(getConsentText());
  }

  /**
   * Counts what is left of the daily lead limit.
   * @return How many more leads may be created now. A blank limit means none.
   */
  public static Integer getLeadsLeft() {
    return toCount(setting.Max_Leads_Per_Day__c) -
      WL_SystemAccess.countEnquiries(getNow().addDays(-1));
  }

  /**
   * Counts what is left of the daily meeting limit.
   * @return How many more meetings may be booked now. A blank limit means none.
   */
  public static Integer getMeetingsLeft() {
    return toCount(setting.Max_Meetings_Per_Day__c) -
      WL_SystemAccess.countMeetings(getNow().addDays(-1));
  }

  /**
   * Checks and tidies details. Optional answers are shortened, never refused.
   * @param raw Details as the visitor gave them
   * @return Tidied details
   * @throws VisitorException when the name, company or email address is not acceptable
   */
  public static Details check(Details raw) {
    Details checked = new Details();
    checked.fullName = tidy(raw.fullName);
    checked.company = tidy(raw.company);
    checked.email = tidy(raw.email).toLowerCase();
    checked.need = shorten(raw.need, MAX_NEED);
    checked.companySize = shorten(raw.companySize, MAX_SHORT_NOTE);
    checked.timing = shorten(raw.timing, MAX_SHORT_NOTE);
    if (
      checked.fullName == '' ||
      checked.company == '' ||
      checked.email == ''
    ) {
      throw new VisitorException(
        'A name, a company and an email address are all needed.'
      );
    }
    if (!isName(checked.fullName)) {
      throw new VisitorException(
        'That name could not be accepted. Please give a name using letters only, up to ' +
          MAX_NAME +
          ' characters.'
      );
    }
    if (!isCompany(checked.company)) {
      throw new VisitorException(
        'That company name could not be accepted. Please give the name only, without links, up to ' +
          MAX_COMPANY +
          ' characters.'
      );
    }
    if (!isEmail(checked.email)) {
      throw new VisitorException(
        'That does not look like a valid email address. Please check it.'
      );
    }
    return checked;
  }

  /**
   * Puts text on one line without control characters. A blank can arrive as the word None.
   * @param value Any text, or null
   * @return Tidied text, never null
   */
  public static String tidy(String value) {
    String tidied = (value ?? '')
      .replaceAll('[\\p{Cc}\\p{Cf}\\s]+', ' ')
      .normalizeSpace();
    return tidied.equalsIgnoreCase('none') || tidied.equalsIgnoreCase('null')
      ? ''
      : tidied;
  }

  /**
   * Writes a problem to the debug log for the administrator. Save errors can quote
   * what a visitor typed, so only their type and place are logged.
   * @param source Class that met the problem
   * @param problem The exception
   */
  public static void logProblem(String source, Exception problem) {
    String detail = problem instanceof SetupException
      ? problem.getMessage()
      : problem.getTypeName() + ' at ' + problem.getStackTraceString();
    System.debug(LoggingLevel.ERROR, source + ': ' + detail);
  }

  private static Boolean isName(String value) {
    return value.length() <= MAX_NAME && Pattern.matches(NAME_PATTERN, value);
  }

  private static Boolean isCompany(String value) {
    return value.length() <= MAX_COMPANY &&
      Pattern.matches(COMPANY_PATTERN, value) &&
      !value.containsIgnoreCase('www.') &&
      !value.contains('//');
  }

  private static Boolean isEmail(String value) {
    return value.length() <= MAX_EMAIL &&
      !value.contains('..') &&
      Pattern.matches(EMAIL_PATTERN, value);
  }

  private static String shorten(String value, Integer maxLength) {
    return tidy(value).replaceAll('[<>]', '').left(maxLength).trim();
  }

  private static Integer toCount(Decimal value) {
    return value?.intValue() ?? 0;
  }
}
