/** Turns a period phrase into calendar dates for the Forecast_Review actions. */
public with sharing class FR_Period {
  public Date startDate;
  public Date endDate;
  public String periodName;

  /**
   * Supports this/last/next + month/quarter/year (calendar periods).
   * Anything else falls back to this quarter, and periodName says so, so the
   * agent never reports numbers under the wrong heading.
   */
  public static FR_Period resolve(String phrase) {
    String p = String.isBlank(phrase)
      ? 'this quarter'
      : phrase.trim()
          .toLowerCase()
          .replace('_', ' ')
          .replace('current', 'this')
          .replace('previous', 'last');
    Integer offset = p.startsWith('last') ? -1 : (p.startsWith('next') ? 1 : 0);
    Date today = Date.today();
    FR_Period r = new FR_Period();
    Integer months;
    if (p.endsWith('month')) {
      months = 1;
      r.startDate = today.toStartOfMonth();
    } else if (p.endsWith('year')) {
      months = 12;
      r.startDate = Date.newInstance(today.year(), 1, 1);
    } else {
      months = 3;
      Integer firstMonth = ((today.month() - 1) / 3) * 3 + 1;
      r.startDate = Date.newInstance(today.year(), firstMonth, 1);
      if (!p.endsWith('quarter')) {
        offset = 0;
        p = 'this quarter ("' + phrase + '" is not supported)';
      }
    }
    r.startDate = r.startDate.addMonths(months * offset);
    r.endDate = r.startDate.addMonths(months).addDays(-1);
    r.periodName =
      p +
      ' (' +
      r.startDate.format() +
      ' to ' +
      r.endDate.format() +
      ')';
    return r;
  }
}
