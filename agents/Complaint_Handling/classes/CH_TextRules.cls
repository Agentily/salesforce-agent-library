/** Shared text and date rules for the Complaint_Handling actions. Reads and saves nothing. */
public with sharing class CH_TextRules {
  /** A reason that can safely be shown to the user. */
  public class ComplaintException extends Exception {
  }

  public static final String UNAVAILABLE = 'The complaint data could not be read. Ask your Salesforce administrator to check that you have the Complaint Handling Access permission set.';
  public static final String NOT_ACCEPTED = 'Salesforce did not accept the change. You may not have edit access to this complaint, or the same text may already be saved.';
  private static final Integer MIN_CARD_DIGITS = 13;

  // English only. A guess about a person ("she seems", "probably") close to a health word.
  private static final Pattern GUESS = Pattern.compile(
    '(?is)\\b(seem(s|ed)?|sound(s|ed)?|appear(s|ed)?|look(s|ed)?|probably|maybe|perhaps|possibly|presumably|(might|may|must|could)\\s+(be|have)|i\\s+(think|guess|suspect|reckon))\\b' +
    '[^.!?\\n]{0,60}\\b(depress\\w*|dementia|alzheimer\\w*|mental\\w*|disab\\w*|autis\\w*|alcoholic|addict\\w*|drunk|suicid\\w*|bipolar|schizo\\w*|senile|vulnerable|pregnan\\w*)\\b'
  );
  private static final Pattern LONG_NUMBER = Pattern.compile(
    '\\d(?:[ -]?\\d){12,18}'
  );

  /**
   * Tidies a short value, such as a name or a status.
   * @param value Text from the agent, or null
   * @return The text without extra spaces, never null
   */
  public static String clean(String value) {
    return (value ?? '').normalizeSpace();
  }

  /**
   * Tidies longer text but keeps its words and line breaks.
   * @param value Text from the agent, or null
   * @return The text with plain line breaks, never null
   */
  public static String cleanText(String value) {
    return (value ?? '').replace('\r\n', '\n').replace('\r', '\n').trim();
  }

  /**
   * Finds out whether the agent passed a yes.
   * @param value Text from the agent, or null
   * @return True only for yes or true
   */
  public static Boolean isYes(String value) {
    return new Set<String>{ 'yes', 'true' }
      .contains(clean(value).toLowerCase());
  }

  /**
   * Reads a date.
   * @param value A date as yyyy-MM-dd
   * @return The date, or null if it is not a real day
   */
  public static Date toDate(String value) {
    String wanted = clean(value);
    if (!Pattern.matches('\\d{4}-\\d{2}-\\d{2}', wanted)) {
      return null;
    }
    List<String> parts = wanted.split('-');
    Integer year = Integer.valueOf(parts[0]);
    Integer month = Integer.valueOf(parts[1]);
    Integer day = Integer.valueOf(parts[2]);
    if (
      year < 1900 ||
      month < 1 ||
      month > 12 ||
      day < 1 ||
      day > Date.daysInMonth(year, month)
    ) {
      return null;
    }
    return Date.newInstance(year, month, day);
  }

  /**
   * Writes a date for people.
   * @param value The date, or null
   * @return For example "5 Mar 2026", or "not recorded"
   */
  public static String formatDay(Date value) {
    return value == null
      ? 'not recorded'
      : Datetime.newInstance(value, Time.newInstance(12, 0, 0, 0))
          .format('d MMM yyyy');
  }

  /**
   * Checks text that will be saved.
   * @param text The tidied text
   * @param label What to call the text in the reason
   * @param maxLength Longest text allowed
   * @return Why the text can't be saved, or blank
   */
  public static String findProblem(
    String text,
    String label,
    Integer maxLength
  ) {
    if (text.length() > maxLength) {
      return label +
        ' is too long. Keep it under ' +
        maxLength +
        ' characters.';
    }
    if (hasCardNumber(text)) {
      return label +
        ' contains what looks like a card number. Leave it out and try again.';
    }
    if (GUESS.matcher(text).find()) {
      return label +
        ' contains a guess about someone\'s health or situation. Leave the guess out. The complaint can be flagged for a person to review, without a reason.';
    }
    return '';
  }

  /**
   * Makes a key that is the same for the same values.
   * @param parts The values
   * @return 64 characters
   */
  public static String toKey(List<String> parts) {
    return EncodingUtil.convertToHex(
      Crypto.generateDigest('SHA-256', Blob.valueOf(JSON.serialize(parts)))
    );
  }

  private static Boolean hasCardNumber(String text) {
    Matcher found = LONG_NUMBER.matcher(text);
    while (found.find()) {
      String digits = found.group().replaceAll('\\D', '');
      if (digits.length() >= MIN_CARD_DIGITS && passesCardCheck(digits)) {
        return true;
      }
    }
    return false;
  }

  // The check digit rule (Luhn) that all payment card numbers follow.
  private static Boolean passesCardCheck(String digits) {
    Integer total = 0;
    Boolean isDoubled = false;
    for (Integer i = digits.length() - 1; i >= 0; i--) {
      Integer digit = Integer.valueOf(digits.substring(i, i + 1));
      if (isDoubled) {
        digit = digit * 2 > 9 ? digit * 2 - 9 : digit * 2;
      }
      total += digit;
      isDoubled = !isDoubled;
    }
    return Math.mod(total, 10) == 0;
  }
}
