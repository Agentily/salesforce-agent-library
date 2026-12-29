@isTest
private class FR_PeriodTest {
  @isTest
  static void resolvesEveryPeriodType() {
    Date t = Date.today();
    FR_Period month = FR_Period.resolve('this month');
    Assert.areEqual(t.toStartOfMonth(), month.startDate);
    FR_Period year = FR_Period.resolve('LAST_YEAR');
    Assert.areEqual(Date.newInstance(t.year() - 1, 1, 1), year.startDate);
    Assert.areEqual(Date.newInstance(t.year() - 1, 12, 31), year.endDate);
    FR_Period current = FR_Period.resolve(null);
    Assert.isTrue(current.startDate <= t && current.endDate >= t);
    FR_Period next = FR_Period.resolve('next quarter');
    Assert.areEqual(current.endDate.addDays(1), next.startDate);
  }

  @isTest
  static void unsupportedPhraseIsDisclosed() {
    FR_Period p = FR_Period.resolve('fiscal sprint 9');
    Assert.areEqual(FR_Period.resolve(null).startDate, p.startDate);
    Assert.isTrue(p.periodName.contains('not supported'));
  }
}
