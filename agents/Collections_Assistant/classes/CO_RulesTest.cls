/** Tests the priority rule, promise states and formatting, in several currencies. */
@IsTest
private class CO_RulesTest {
  private static final Map<String, CO_Rules.Band> BANDS = new Map<String, CO_Rules.Band>{
    CO_Rules.DEFAULT_BAND => new CO_Rules.Band(1000, 10000),
    'JPY' => new CO_Rules.Band(150000, 1500000)
  };

  private static Integer scoreOf(CO_Position position) {
    return CO_Rules.getScore(position, BANDS).points;
  }

  @IsTest
  static void shouldGiveAgePoints_WhenInvoiceReachesEachLimit() {
    Map<Integer, Integer> pointsByDays = new Map<Integer, Integer>{
      1 => 20,
      30 => 20,
      31 => 30,
      60 => 30,
      61 => 40,
      90 => 40,
      91 => 50
    };
    for (Integer days : pointsByDays.keySet()) {
      CO_Position position = CO_TestData.buildPosition('Age');
      CO_TestData.addInvoice(position, days, 5, 'USD');
      Assert.areEqual(
        pointsByDays.get(days),
        scoreOf(position),
        'Age points plus 10 for a low amount, at days: ' + days
      );
    }
  }

  @IsTest
  static void shouldGiveAmountPoints_WhenTotalReachesEachBand() {
    Map<Decimal, Integer> pointsByAmount = new Map<Decimal, Integer>{
      999.99 => 20,
      1000 => 30,
      9999.99 => 30,
      10000 => 40
    };
    for (Decimal amount : pointsByAmount.keySet()) {
      CO_Position position = CO_TestData.buildPosition('Amount');
      CO_TestData.addInvoice(position, 5, amount, 'USD');
      Assert.areEqual(
        pointsByAmount.get(amount),
        scoreOf(position),
        'Amount points plus 10 for age, at: ' + amount
      );
    }
  }

  @IsTest
  static void shouldUseCurrencyBand_WhenCurrencyHasItsOwn() {
    CO_Position position = CO_TestData.buildPosition('Yen');
    CO_TestData.addInvoice(position, 5, 100000, 'JPY');
    Assert.areEqual(
      20,
      scoreOf(position),
      '100,000 yen is a low amount in the yen band'
    );
  }

  @IsTest
  static void shouldNotAddCurrencies_WhenAccountHasTwo() {
    CO_Position position = CO_TestData.buildPosition('Two');
    CO_TestData.addInvoice(position, 5, 900, 'USD');
    CO_TestData.addInvoice(position, 5, 900, 'EUR');
    Assert.areEqual(
      20,
      scoreOf(position),
      '900 and 900 in two currencies must not become a medium amount'
    );
    Assert.areEqual(
      'EUR 900.00; USD 900.00',
      CO_Rules.formatTotals(
        CO_Position.sumByCurrency(position.getCollectable())
      ),
      'Each currency keeps its own total'
    );
  }

  @IsTest
  static void shouldCapPromisePoints_WhenThreeAreBroken() {
    CO_Position position = CO_TestData.buildPosition('Broken');
    CO_TestData.addInvoice(position, 5, 100, 'USD');
    for (Integer i = 1; i <= 3; i++) {
      CO_TestData.addPromise(position, -i, 50, 'USD', 100);
    }
    Assert.areEqual(
      50,
      scoreOf(position),
      '10 for age, 10 for amount and 30 at most for broken promises'
    );
  }

  @IsTest
  static void shouldIgnoreInvoice_WhenDisputed() {
    CO_Position position = CO_TestData.buildPosition('Disputed');
    CO_TestData.addInvoice(position, 200, 50000, 'USD').isDisputed = true;
    CO_TestData.addInvoice(position, 5, 100, 'USD');
    Assert.areEqual(
      20,
      scoreOf(position),
      'Only the undisputed invoice counts'
    );
  }

  @IsTest
  static void shouldMarkPromiseMet_WhenBalanceFellByAmount() {
    CO_Position position = CO_TestData.buildPosition('Met');
    CO_TestData.addInvoice(position, 5, 60, 'USD');
    CO_Position.Promise item = CO_TestData.addPromise(
      position,
      -1,
      40,
      'USD',
      100
    );
    Assert.areEqual(
      CO_Position.PromiseState.MET,
      position.getStateOf(item),
      'The balance fell from 100 to 60, which covers 40'
    );
  }

  @IsTest
  static void shouldMarkPromiseBroken_WhenPartlyPaidAndLate() {
    CO_Position position = CO_TestData.buildPosition('Part');
    CO_TestData.addInvoice(position, 5, 60.01, 'USD');
    CO_Position.Promise item = CO_TestData.addPromise(
      position,
      -1,
      40,
      'USD',
      100
    );
    Assert.areEqual(
      CO_Position.PromiseState.BROKEN,
      position.getStateOf(item),
      'One cent short is not met'
    );
  }

  @IsTest
  static void shouldKeepPromiseWaiting_WhenDueToday() {
    CO_Position position = CO_TestData.buildPosition('Today');
    CO_TestData.addInvoice(position, 5, 100, 'USD');
    CO_Position.Promise item = CO_TestData.addPromise(
      position,
      0,
      40,
      'USD',
      100
    );
    Assert.areEqual(
      CO_Position.PromiseState.WAITING,
      position.getStateOf(item),
      'The customer has until the end of the promise date'
    );
  }

  @IsTest
  static void shouldIgnoreNewInvoice_WhenCheckingPromise() {
    CO_Position position = CO_TestData.buildPosition('New');
    CO_TestData.addInvoice(position, 5, 60, 'USD');
    CO_TestData.addInvoice(position, -10, 500, 'USD')
      .createdOn = Datetime.now();
    CO_Position.Promise item = CO_TestData.addPromise(
      position,
      -1,
      40,
      'USD',
      100
    );
    Assert.areEqual(
      40,
      position.getReductionSince(item),
      'An invoice created after the promise must not hide the payment'
    );
  }

  @IsTest
  static void shouldIgnoreOtherCurrency_WhenCheckingPromise() {
    CO_Position position = CO_TestData.buildPosition('Other');
    CO_TestData.addInvoice(position, 5, 100, 'EUR');
    CO_TestData.addInvoice(position, 5, 100, 'USD');
    CO_Position.Promise item = CO_TestData.addPromise(
      position,
      -1,
      40,
      'EUR',
      100
    );
    Assert.areEqual(
      0,
      position.getReductionSince(item),
      'The dollar invoice has nothing to do with the euro promise'
    );
  }

  @IsTest
  static void shouldChooseStage_WhenDaysReachEachLimit() {
    Assert.areEqual(CO_Rules.Stage.FRIENDLY, CO_Rules.getStage(30), 'Day 30');
    Assert.areEqual(CO_Rules.Stage.CLEAR, CO_Rules.getStage(31), 'Day 31');
    Assert.areEqual(CO_Rules.Stage.CLEAR, CO_Rules.getStage(60), 'Day 60');
    Assert.areEqual(CO_Rules.Stage.SERIOUS, CO_Rules.getStage(61), 'Day 61');
  }

  @IsTest
  static void shouldFormatMoney_WhenAmountsVary() {
    Assert.areEqual(
      'USD 1,234,567.80',
      CO_Rules.formatMoney(1234567.8, 'USD'),
      'Thousands are separated'
    );
    Assert.areEqual(
      'EUR 999.00',
      CO_Rules.formatMoney(999, 'EUR'),
      'Two decimals are always shown'
    );
    Assert.areEqual(
      'USD 0.00',
      CO_Rules.formatMoney(null, 'USD'),
      'Blank is 0'
    );
  }

  @IsTest
  static void shouldReadPackagedBands_WhenAsked() {
    Map<String, CO_Rules.Band> bands = CO_Rules.getBands();
    Assert.isTrue(
      bands.containsKey(CO_Rules.DEFAULT_BAND),
      'The Default record is packaged'
    );
    Assert.isTrue(
      bands.get(CO_Rules.DEFAULT_BAND).highFrom >
      bands.get(CO_Rules.DEFAULT_BAND).mediumFrom,
      'High must start above medium'
    );
  }
}
