/**
 * Settings, limits and text checks shared by the Public_Service_Requests actions.
 * Everything a visitor types passes through here before it is shown or saved.
 */
public with sharing class PS_Rules {
  private static final Integer MAX_NAME = 80;
  private static final Integer MAX_EMAIL = 80;
  private static final Integer DEFAULT_FAILED_CHECKS = 5;
  private static final Integer DEFAULT_PAUSE_MINUTES = 30;
  private static final String NAME_PATTERN = '[\\p{L}\\p{M}][\\p{L}\\p{M}\'’., \\-]*';
  private static final String EMAIL_PATTERN = '[a-z0-9_%+\\-][a-z0-9._%+\\-]*@([a-z0-9]([a-z0-9\\-]*[a-z0-9])?\\.)+[a-z]{2,24}';
  private static final String PHONE_PATTERN = '[+0-9 ()./\\-]{6,26}';
  private static final String PERSON_PATTERN = '(?s).*\\b(Mr|Mrs|Ms|Mx)\\b\\.?\\s+\\p{Lu}.*';
  private static final Set<String> EMPTY_WORDS = new Set<String>{
    'none',
    'null',
    'n/a',
    'na',
    'unknown',
    'not provided',
    'not given',
    'not specified',
    'not stated',
    'not mentioned',
    'missing',
    'blank',
    'tbc',
    '-',
    '?'
  };

  /** The message is safe to show the visitor. */
  public class VisitorException extends Exception {
  }

  @TestVisible
  private static Datetime fixedNow;

  /** The Default setting, read once per transaction. */
  public static PS_Setting__mdt setting {
    get {
      if (setting == null) {
        setting = PS_SystemAccess.getSetting();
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
   * Counts what is left of the daily limit. A blank limit means none.
   * @return How many more requests may be opened now
   */
  public static Integer getRequestsLeft() {
    return toCount(setting.Max_Requests_Per_Day__c, 0) -
      PS_SystemAccess.countRequests(getNow().addDays(-1));
  }

  /**
   * Gets the limit for one conversation. A blank limit means one request.
   * @return How many requests one messaging session may open
   */
  public static Integer getConversationLimit() {
    return toCount(setting.Max_Requests_Per_Conversation__c, 1);
  }

  /**
   * Gets the limit for wrong codes. Never unlimited.
   * @return How many failed checks are allowed before checks are paused
   */
  public static Integer getFailedCheckLimit() {
    return Math.max(
      1,
      toCount(setting.Max_Failed_Checks__c, DEFAULT_FAILED_CHECKS)
    );
  }

  /**
   * Gets the end of a pause that starts now.
   * @return When checks may continue
   */
  public static Datetime getPauseEnd() {
    return getNow()
      .addMinutes(
        Math.max(1, toCount(setting.Pause_Minutes__c, DEFAULT_PAUSE_MINUTES))
      );
  }

  /**
   * Puts text on one line, without control characters or markup. Words that only
   * say that nothing was given, such as None, become blank.
   * @param value Any text, or null
   * @return Tidied text, never null
   */
  public static String tidy(String value) {
    String tidied = (value ?? '')
      .replaceAll('[\\p{Cc}\\p{Cf}\\s]+', ' ')
      .replaceAll('[<>]', '')
      .normalizeSpace()
      .replaceFirst('^[=+@]+\\s*', '');
    return EMPTY_WORDS.contains(tidied.toLowerCase().removeEnd('.'))
      ? ''
      : tidied;
  }

  /**
   * Checks one free-text detail.
   * @param value What the visitor gave
   * @param label What the detail is called, for the message
   * @param maxLength Longest text accepted
   * @return Tidied text, blank when nothing was given
   * @throws VisitorException when it is too long, has a link or names a person
   */
  public static String checkText(
    String value,
    String label,
    Integer maxLength
  ) {
    String tidied = tidy(value);
    if (tidied.length() > maxLength) {
      throw new VisitorException(
        'The text for "' +
          label +
          '" is too long. Please use up to ' +
          maxLength +
          ' characters.'
      );
    }
    if (tidied.contains('://') || tidied.containsIgnoreCase('www.')) {
      throw new VisitorException(
        'Links cannot be accepted. Please describe it in words.'
      );
    }
    if (Pattern.matches(PERSON_PATTERN, tidied)) {
      refusePerson();
    }
    return tidied;
  }

  /**
   * Refuses a report that says who did something.
   * @throws VisitorException always
   */
  public static void refusePerson() {
    throw new VisitorException(
      'This chat cannot take reports that name or point to a person. You can report the problem itself without saying who did it, or ask to speak to a person.'
    );
  }

  /**
   * Checks an optional name.
   * @param value Name as given
   * @return Tidied name, or blank
   * @throws VisitorException when it is not acceptable
   */
  public static String checkName(String value) {
    String tidied = tidy(value);
    if (
      tidied != '' &&
      (tidied.length() > MAX_NAME || !Pattern.matches(NAME_PATTERN, tidied))
    ) {
      throw new VisitorException(
        'That name could not be accepted. Please use letters only, or leave it out.'
      );
    }
    return tidied;
  }

  /**
   * Checks the format of an optional email address.
   * @param value Address as given
   * @return Tidied address, or blank
   * @throws VisitorException when it is not acceptable
   */
  public static String checkEmail(String value) {
    String tidied = tidy(value).toLowerCase();
    if (
      tidied != '' &&
      (tidied.length() > MAX_EMAIL ||
      tidied.contains('..') ||
      !Pattern.matches(EMAIL_PATTERN, tidied))
    ) {
      throw new VisitorException(
        'That does not look like a valid email address. Please check it, or leave it out.'
      );
    }
    return tidied;
  }

  /**
   * Checks the format of an optional phone number. Its leading plus sign is kept.
   * @param value Number as given
   * @return Tidied number, or blank
   * @throws VisitorException when it is not acceptable
   */
  public static String checkPhone(String value) {
    String plusSign = (value ?? '').trim().startsWith('+') ? '+' : '';
    String tidied = tidy(value);
    if (tidied == '') {
      return '';
    }
    tidied = plusSign + tidied;
    if (
      !Pattern.matches(PHONE_PATTERN, tidied) ||
      tidied.replaceAll('[^0-9]', '').length() < 6
    ) {
      throw new VisitorException(
        'That does not look like a valid phone number. Please check it, or leave it out.'
      );
    }
    return tidied;
  }

  /**
   * Reads a messaging session Id. In a preview there is none.
   * @param value Session Id from the platform
   * @return The Id, or null when it is not a messaging session
   */
  public static String toSessionKey(String value) {
    if (value instanceof Id) {
      Id recordId = (Id) value;
      if (String.valueOf(recordId.getSobjectType()) == 'MessagingSession') {
        return recordId;
      }
    }
    return null;
  }

  /**
   * Writes a problem to the debug log for the administrator. Save errors can quote
   * what a visitor typed, so only their type and place are logged.
   * @param source Class that met the problem
   * @param problem The exception
   */
  public static void logProblem(String source, Exception problem) {
    System.debug(
      LoggingLevel.ERROR,
      source +
        ': ' +
        problem.getTypeName() +
        ' at ' +
        problem.getStackTraceString()
    );
  }

  private static Integer toCount(Decimal value, Integer whenBlank) {
    return value?.intValue() ?? whenBlank;
  }
}
