/**
 * The collection rules shared by every Collections_Assistant action: priority
 * points, reminder stages, and how amounts and dates are written.
 * Change the points and stages here. Amount bands are CO_Amount_Band__mdt records.
 */
public with sharing class CO_Rules {
  /** A problem that is safe to show to the user. */
  public class CollectionsException extends Exception {
  }

  /** Reminder tones, from gentlest to most serious. */
  public enum Stage {
    FRIENDLY,
    CLEAR,
    SERIOUS
  }

  /** Overdue totals from which an amount is medium or high, in one currency. */
  public class Band {
    public Decimal mediumFrom;
    public Decimal highFrom;

    /**
     * Sets both limits.
     * @param mediumFrom Medium from this amount
     * @param highFrom High from this amount
     */
    public Band(Decimal mediumFrom, Decimal highFrom) {
      this.mediumFrom = mediumFrom;
      this.highFrom = highFrom;
    }
  }

  /** Priority points for one account, with the reasons. */
  public class Score {
    public Integer points;
    public String reasons;
  }

  public static final String DEFAULT_BAND = 'DEFAULT';
  public static final String UNAVAILABLE = 'The collections data could not be read. Ask your Salesforce administrator to check that you have the Collections Assistant Access permission set.';
  public static final String RULE = 'Priority points, 0 to 100. Oldest overdue invoice: 1 to 30 days 10, 31 to 60 days 20, 61 to 90 days 30, over 90 days 40. Largest overdue total in a single currency: low 10, medium 20, high 30. Broken promises: 15 each, 30 at most. On equal points, the oldest debt comes first, then account name. Disputed invoices do not count. Currencies are never added together or converted.';

  private static final Integer FIRST_LIMIT_DAYS = 30;
  private static final Integer SECOND_LIMIT_DAYS = 60;
  private static final Integer THIRD_LIMIT_DAYS = 90;
  private static final Integer POINTS_PER_BROKEN_PROMISE = 15;
  private static final Integer MAX_BROKEN_PROMISE_POINTS = 30;
  private static final Band FALLBACK_BAND = new Band(1000, 10000);

  /**
   * Scores one account. See RULE for the points.
   * @param position The account's open invoices and promises
   * @param bands Amount bands by currency code, from getBands()
   * @return The points and the reasons for them
   */
  public static Score getScore(CO_Position position, Map<String, Band> bands) {
    Integer days = position.getOldestDaysOverdue();
    Integer agePoints = days == 0 ? 0 : (getAgeGroup(days) + 1) * 10;
    Integer amountPoints = 0;
    Map<String, Decimal> totals = CO_Position.sumByCurrency(
      position.getCollectable()
    );
    for (String currencyCode : totals.keySet()) {
      amountPoints = Math.max(
        amountPoints,
        getAmountPoints(totals.get(currencyCode), currencyCode, bands)
      );
    }
    Integer broken = position.getPromisesIn(CO_Position.PromiseState.BROKEN)
      .size();
    Integer brokenPoints = Math.min(
      MAX_BROKEN_PROMISE_POINTS,
      broken * POINTS_PER_BROKEN_PROMISE
    );
    Score result = new Score();
    result.points = agePoints + amountPoints + brokenPoints;
    result.reasons =
      'oldest invoice ' +
      days +
      (days == 1 ? ' day' : ' days') +
      ' overdue: ' +
      agePoints +
      '; amount: ' +
      amountPoints +
      '; broken promises (' +
      broken +
      '): ' +
      brokenPoints;
    return result;
  }

  private static Integer getAmountPoints(
    Decimal total,
    String currencyCode,
    Map<String, Band> bands
  ) {
    Band band = bands.get(currencyCode) ?? bands.get(DEFAULT_BAND) ??
      FALLBACK_BAND;
    if (total >= band.highFrom) {
      return 30;
    }
    return total >= band.mediumFrom ? 20 : 10;
  }

  /**
   * Reads the packaged amount bands.
   * @return Amount bands by currency code in capitals, plus DEFAULT
   */
  public static Map<String, Band> getBands() {
    Map<String, Band> bands = new Map<String, Band>();
    for (CO_Amount_Band__mdt item : CO_Amount_Band__mdt.getAll().values()) {
      bands.put(
        item.DeveloperName.toUpperCase(),
        new Band(item.Medium_From__c, item.High_From__c)
      );
    }
    return bands;
  }

  /**
   * Finds the ageing group of an invoice.
   * @param days Days overdue, 1 or more
   * @return Ageing group: 0 for 1 to 30 days, 1 for 31 to 60, 2 for 61 to 90, 3 for more
   */
  public static Integer getAgeGroup(Integer days) {
    if (days <= FIRST_LIMIT_DAYS) {
      return 0;
    }
    if (days <= SECOND_LIMIT_DAYS) {
      return 1;
    }
    return days <= THIRD_LIMIT_DAYS ? 2 : 3;
  }

  /**
   * Chooses the reminder tone for an account.
   * @param days Days since the oldest collectable invoice was due
   * @return FRIENDLY to 30 days, CLEAR to 60 days, SERIOUS after that
   */
  public static Stage getStage(Integer days) {
    if (days <= FIRST_LIMIT_DAYS) {
      return Stage.FRIENDLY;
    }
    return days <= SECOND_LIMIT_DAYS ? Stage.CLEAR : Stage.SERIOUS;
  }

  /**
   * Writes an amount with its currency.
   * @param amount The amount; blank counts as 0
   * @param currencyCode Three-letter currency code
   * @return For example "USD 1,234.50", the same in every locale
   */
  public static String formatMoney(Decimal amount, String currencyCode) {
    List<String> parts = (amount ?? 0)
      .setScale(2, RoundingMode.HALF_UP)
      .toPlainString()
      .split('\\.');
    return currencyCode +
      ' ' +
      parts[0].replaceAll('(\\d)(?=(\\d{3})+$)', '$1,') +
      '.' +
      parts[1];
  }

  /**
   * Writes totals, one for each currency.
   * @param totals Amounts by currency code
   * @return For example "EUR 5.00; USD 1,234.50", or "none"
   */
  public static String formatTotals(Map<String, Decimal> totals) {
    List<String> currencyCodes = new List<String>(totals.keySet());
    currencyCodes.sort();
    List<String> parts = new List<String>();
    for (String currencyCode : currencyCodes) {
      parts.add(formatMoney(totals.get(currencyCode), currencyCode));
    }
    return parts.isEmpty() ? 'none' : String.join(parts, '; ');
  }

  /**
   * Writes a date.
   * @param value The date, or null
   * @return For example "5 Mar 2026", or "not set"
   */
  public static String formatDay(Date value) {
    return value == null
      ? 'not set'
      : Datetime.newInstance(value, Time.newInstance(12, 0, 0, 0))
          .format('d MMM yyyy');
  }
}
