/** Settings, shared wording and small helpers of the Partner_Deal_Registration actions. */
public with sharing class DR_Rules {
  public static final String UNAVAILABLE = 'This is not available right now. Please try again later, or ask for a person.';
  public static final String NO_CONFLICT = 'No conflict found';
  public static final String NEEDS_REVIEW = 'Needs review by the channel team';
  private static final Set<String> EMPTY_WORDS = new Set<String>{
    '-',
    'n/a',
    'na',
    'none',
    'not given',
    'not provided',
    'null',
    'unknown'
  };

  /** A refusal whose message is safe to show to a partner. */
  public class RefusalException extends Exception {
  }

  /** The packaged settings. Tests replace them. */
  @TestVisible
  private static DR_Setting__mdt setting {
    get {
      if (setting == null) {
        // A query, because getInstance() cuts long text at 255 characters.
        setting = [
          SELECT
            Protection_Days__c,
            Max_Checks_Per_Day__c,
            Currencies__c,
            Shared_Domains__c
          FROM DR_Setting__mdt
          WHERE DeveloperName = 'Default'
          LIMIT 1
        ];
      }
      return setting;
    }
    set;
  }

  /**
   * Gives the number of days from approval to expiry.
   * @return Days, or null if none are set
   */
  public static Integer getProtectionDays() {
    return setting.Protection_Days__c?.intValue();
  }

  /**
   * Gives the daily limit of conflict checks for one partner.
   * @return The limit. Zero if it is not set, so that a missing setting never opens the check.
   */
  public static Integer getMaxChecksPerDay() {
    return setting.Max_Checks_Per_Day__c?.intValue() ?? 0;
  }

  /**
   * Gives the currencies partners may use.
   * @return Upper-case currency codes
   */
  public static List<String> getCurrencies() {
    return splitSetting(setting.Currencies__c?.toUpperCase());
  }

  /**
   * Gives the domains that do not identify one customer.
   * @return Lower-case domains
   */
  public static Set<String> getSharedDomains() {
    return new Set<String>(
      splitSetting(setting.Shared_Domains__c?.toLowerCase())
    );
  }

  private static List<String> splitSetting(String value) {
    List<String> parts = new List<String>();
    for (String part : (value ?? '').split('[,;\\s]+')) {
      if (part != '') {
        parts.add(part);
      }
    }
    return parts;
  }

  /**
   * Puts text on one line, so that it cannot imitate other lines of a summary.
   * @param value Text from a person
   * @return Tidy text. Blank for words that only say that there is no value.
   */
  public static String tidy(String value) {
    String tidied = (value ?? '')
      .replaceAll('[\\p{Cntrl}\\p{Cf}\\p{Z}\\s]+', ' ')
      .trim();
    return EMPTY_WORDS.contains(tidied.toLowerCase()) ? '' : tidied;
  }

  /**
   * Writes a date the same way in every locale.
   * @param value Date
   * @return For example 5 Mar 2031
   */
  public static String formatDate(Date value) {
    return Datetime.newInstance(value, Time.newInstance(12, 0, 0, 0))
      .format('d MMM yyyy');
  }

  /**
   * Writes an amount the same way in every locale.
   * @param amount Amount
   * @param currencyCode Three-letter currency code
   * @return For example EUR 25,000.00
   */
  public static String formatMoney(Decimal amount, String currencyCode) {
    List<String> parts = amount.setScale(2).toPlainString().split('\\.');
    return currencyCode +
      ' ' +
      parts[0].replaceAll('(?<=\\d)(?=(\\d{3})+$)', ',') +
      '.' +
      parts[1];
  }

  /**
   * Logs an unexpected problem by type only. Its message may name records.
   * @param source Class that caught it
   * @param problem The problem
   */
  public static void logProblem(String source, Exception problem) {
    System.debug(
      LoggingLevel.ERROR,
      source +
        ': ' +
        problem.getTypeName() +
        ' ' +
        problem.getStackTraceString()
    );
  }
}
