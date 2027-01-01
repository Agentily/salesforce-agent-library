/** Shared text and date rules for the Insurance_Claim_Intake actions. Reads and saves nothing. */
public with sharing class CI_TextRules {
  public static final String TRY_LATER = 'Something went wrong, so this could not be done right now. Please try again later, or ask for a person.';
  public static final String HEALTH_REMOVED = '[health detail removed]';
  public static final String NUMBER_REMOVED = '[number removed]';

  private static final List<String> DAYS = new List<String>{
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday'
  };
  private static final List<String> MONTHS = new List<String>{
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December'
  };
  private static final Date A_MONDAY = Date.newInstance(2024, 1, 1);

  private static final String BODY_PART =
    '(legs?|arms?|wrists?|ankles?|ribs?|neck|back|head|hands?|fingers?|shoulders?|knees?|foot|feet|nose|hips?|spine|skull|collarbone|pelvis)' +
    // "Broke my back window" is damage, not an injury.
    '(?!\\s+(windows?|windscreen|doors?|gates?|wheels?|lights?|lamps?|bumper|seats?|garden|yard|wall|fence|room|porch|rests?)\\b)';
  // English only. Simple wording for injuries and medical care. It can't catch everything.
  private static final Pattern HEALTH = Pattern.compile(
    '(?i)\\b(' +
      '(broke|breaks?|fractured?|sprain(s|ed)?|injur(es?|ed)|hurts?|cuts?|burn(s|ed|t)?|twist(s|ed)?|dislocated?|bruis(es?|ed))\\s+(his|her|my|their|our|your)\\s+((left|right|upper|lower)\\s+)?' +
      BODY_PART +
      '|(broken|fractured|sprained|injured|dislocated|bruised|twisted)\\s+((left|right|upper|lower)\\s+)?' +
      BODY_PART +
      '|whiplash|concussions?|concussed|internal bleeding|amputat\\w+|paraly[sz]ed|diagnos\\w+|unconscious' +
      '|heart (attack|condition)|diabet\\w+|pregnan\\w+|miscarriage' +
      ')\\b'
  );
  private static final Pattern LONG_NUMBER = Pattern.compile(
    '\\d(?:[ -]?\\d){12,18}'
  );

  /**
   * Tidies a short value, such as a policy number.
   * @param value Text from the agent, or null
   * @return The text without extra spaces, never null
   */
  public static String clean(String value) {
    return (value ?? '').normalizeSpace();
  }

  /**
   * Removes card-like numbers and simple health details before text is shown or saved.
   * @param value Text from the agent, or null
   * @return Tidied text with a marker where something was removed, never null
   */
  public static String redact(String value) {
    return HEALTH.matcher(
        LONG_NUMBER.matcher(clean(value)).replaceAll(NUMBER_REMOVED)
      )
      .replaceAll(HEALTH_REMOVED);
  }

  /**
   * Makes policy numbers comparable: "p 1001" and "P-1001" are the same.
   * @param value A policy number, or null
   * @return Letters and digits only, in capitals
   */
  public static String toKey(String value) {
    return (value ?? '').toUpperCase().replaceAll('[^\\p{L}\\p{N}]', '');
  }

  /**
   * Reads a date strictly.
   * @param value Text in the form yyyy-MM-dd
   * @return The date, or null if it is not a real date
   */
  public static Date parseDay(String value) {
    String text = clean(value);
    if (!Pattern.matches('\\d{4}-\\d{2}-\\d{2}', text)) {
      return null;
    }
    List<String> parts = text.split('-');
    Integer year = Integer.valueOf(parts[0]);
    Integer month = Integer.valueOf(parts[1]);
    Integer day = Integer.valueOf(parts[2]);
    Boolean isReal =
      year >= 1900 &&
      month >= 1 &&
      month <= 12 &&
      day >= 1 &&
      day <= Date.daysInMonth(year, month);
    return isReal ? Date.newInstance(year, month, day) : null;
  }

  /**
   * Writes a date for people, the same way in every locale.
   * @param value The date, or null
   * @return For example "5 March 2026", or "no date recorded"
   */
  public static String formatDay(Date value) {
    return value == null
      ? 'no date recorded'
      : value.day() + ' ' + MONTHS[value.month() - 1] + ' ' + value.year();
  }

  /**
   * Writes a date with its weekday, so that a wrong date is easy to notice.
   * @param value The date
   * @return For example "Thursday 5 March 2026"
   */
  public static String formatLongDay(Date value) {
    Integer position = Math.mod(
      Math.mod(A_MONDAY.daysBetween(value), 7) + 7,
      7
    );
    return DAYS[position] + ' ' + formatDay(value);
  }

  /**
   * Checks an Id before it is used in a query.
   * @param value Text that should be a contact Id
   * @return The Id, or null if it is not one
   */
  public static Id toContactId(String value) {
    if (!(value instanceof Id)) {
      return null;
    }
    Id recordId = (Id) value;
    return recordId.getSobjectType() == Contact.SObjectType ? recordId : null;
  }
}
