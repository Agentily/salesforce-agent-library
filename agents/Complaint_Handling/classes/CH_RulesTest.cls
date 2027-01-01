/** Tests the date and text rules. Needs no records. */
@IsTest
private class CH_RulesTest {
  private static String findSettingProblem() {
    try {
      CH_Deadlines.getSetting();
    } catch (CH_TextRules.ComplaintException e) {
      return e.getMessage();
    }
    return '';
  }

  private static String findTextProblem(String text) {
    return CH_TextRules.findProblem(text, 'The note', 100);
  }

  @IsTest
  static void shouldSkipWeekends_WhenWorkingDaysAreUsed() {
    // 2 January 2026 was a Friday.
    Date friday = Date.newInstance(2026, 1, 2);
    Assert.areEqual(
      Date.newInstance(2026, 1, 5),
      CH_Deadlines.addDays(friday, 1, true),
      'One working day after Friday is Monday'
    );
    Assert.areEqual(
      Date.newInstance(2026, 1, 9),
      CH_Deadlines.addDays(friday, 5, true),
      'Five working days are one week'
    );
    Assert.areEqual(
      Date.newInstance(2026, 1, 5),
      CH_Deadlines.addDays(Date.newInstance(2026, 1, 3), 1, true),
      'One working day after Saturday is Monday'
    );
  }

  @IsTest
  static void shouldCountEveryDay_WhenCalendarDaysAreUsed() {
    CH_TestData.useSettings(2, 10, false, false);
    CH_Deadlines.DueDates due = CH_Deadlines.getDueDates(
      Date.newInstance(2026, 1, 2)
    );
    Assert.areEqual(
      Date.newInstance(2026, 1, 4),
      due.acknowledgement,
      'A Sunday counts'
    );
    Assert.areEqual(
      Date.newInstance(2026, 1, 12),
      due.finalResponse,
      'Ten days later'
    );
  }

  @IsTest
  static void shouldLabelSampleValues_WhenSettingIsSample() {
    CH_TestData.useSettings(3, 20, true, true);
    Assert.areEqual(
      'SAMPLE due dates (3 and 20 working days, Monday to Friday, public holidays not taken out). Your company must replace these sample settings with its own rules.',
      CH_Deadlines.describeSource(),
      'The label'
    );
  }

  @IsTest
  static void shouldNameCompanySettings_WhenSettingIsNotSample() {
    CH_TestData.useSettings(2, 10, false, false);
    Assert.areEqual(
      'Due dates from your company\'s settings (2 and 10 calendar days).',
      CH_Deadlines.describeSource(),
      'No sample label'
    );
  }

  @IsTest
  static void shouldRefuseSetting_WhenDaysMakeNoSense() {
    CH_TestData.useSettings(10, 5, true, false);
    Assert.isTrue(
      findSettingProblem().contains('missing or not valid'),
      'The final response can\'t be due before the acknowledgement'
    );
    CH_TestData.useSettings(0, 5, true, false);
    Assert.isTrue(
      findSettingProblem().contains('missing or not valid'),
      'Zero days'
    );
  }

  @IsTest
  static void shouldReadPackagedSetting_WhenNothingIsReplaced() {
    Assert.areEqual('', findSettingProblem(), 'The Default record is usable');
  }

  @IsTest
  static void shouldDescribeDueDate_WhenDateIsPastTodayOrLater() {
    Date today = Date.today();
    Assert.areEqual(
      'Reply: OVERDUE by 1 day (was due ' +
        CH_TextRules.formatDay(today.addDays(-1)) +
        ')',
      CH_Deadlines.describe('Reply', today.addDays(-1), null),
      'Yesterday'
    );
    Assert.areEqual(
      'Reply: due ' + CH_TextRules.formatDay(today) + ' (today)',
      CH_Deadlines.describe('Reply', today, null),
      'Today is not overdue'
    );
    Assert.areEqual(
      'Reply: due ' + CH_TextRules.formatDay(today.addDays(2)) + ' (in 2 days)',
      CH_Deadlines.describe('Reply', today.addDays(2), null),
      'In two days'
    );
  }

  @IsTest
  static void shouldNotSayOverdue_WhenSentDateIsRecorded() {
    String result = CH_Deadlines.describe(
      'Reply',
      Date.newInstance(2026, 1, 5),
      Date.newInstance(2026, 1, 7)
    );
    Assert.areEqual(
      'Reply: recorded as sent on 7 Jan 2026 (was due 5 Jan 2026)',
      result,
      'Sent late'
    );
  }

  @IsTest
  static void shouldReadOnlyRealDates_WhenTextIsGiven() {
    Assert.areEqual(
      Date.newInstance(2024, 2, 29),
      CH_TextRules.toDate(' 2024-02-29 '),
      'A leap day'
    );
    for (
      String wrong : new List<String>{
        null,
        '',
        'tomorrow',
        '2026-02-29',
        '2026-13-01',
        '2026-00-10',
        '01-02-2026'
      }
    ) {
      Assert.isNull(CH_TextRules.toDate(wrong), 'Not a date: ' + wrong);
    }
  }

  @IsTest
  static void shouldRefuseText_WhenItHasCardNumber() {
    Assert.isTrue(
      findTextProblem('Charged to 4111 1111 1111 1111 twice')
        .contains('card number'),
      'A test card number'
    );
    Assert.areEqual(
      '',
      findTextProblem('Parcel 1234567890123456 is lost'),
      'A parcel number that is not a card number'
    );
  }

  @IsTest
  static void shouldRefuseText_WhenItGuessesAboutHealth() {
    for (
      String guess : new List<String>{
        'She seems depressed',
        'I think he has dementia',
        'Customer is probably an alcoholic',
        'They might be mentally ill'
      }
    ) {
      Assert.isTrue(
        findTextProblem(guess).contains('guess about someone\'s health'),
        'A guess: ' + guess
      );
    }
  }

  @IsTest
  static void shouldAcceptText_WhenItStatesFacts() {
    for (
      String fact : new List<String>{
        'The chair seems unstable and the box looked open.',
        'I think you sent the wrong size.',
        'Customer asked for large print letters.'
      }
    ) {
      Assert.areEqual('', findTextProblem(fact), 'A fact: ' + fact);
    }
  }

  @IsTest
  static void shouldRefuseText_WhenItIsTooLong() {
    Assert.areEqual(
      'The note is too long. Keep it under 100 characters.',
      findTextProblem('a'.repeat(101)),
      'Over the limit'
    );
  }
}
