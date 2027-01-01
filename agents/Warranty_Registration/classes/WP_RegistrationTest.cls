/** Tests for checking and saving a product registration. */
@IsTest
private class WP_RegistrationTest {
  private static final Date TODAY = Date.today();
  private static final String BOUGHT = String.valueOf(TODAY.addDays(-10));

  @TestSetup
  static void createRecords() {
    WP_TestData.createBase();
  }

  private static WP_CheckRegistration.Result check(
    String customerId,
    String product,
    String serialNumber,
    String purchaseDate
  ) {
    return WP_CheckRegistration.execute(
      new List<WP_CheckRegistration.Request>{
        WP_TestData.askRegistration(
          customerId,
          product,
          serialNumber,
          purchaseDate
        )
      }
    )[0];
  }

  private static WP_CheckRegistration.Result checkKettle(String serialNumber) {
    return check(
      WP_TestData.getOwner().Id,
      WP_TestData.PRODUCT_NAME,
      serialNumber,
      BOUGHT
    );
  }

  private static WP_RegisterProduct.Result save(
    WP_RegisterProduct.Request request
  ) {
    return WP_RegisterProduct.execute(
      new List<WP_RegisterProduct.Request>{ request }
    )[0];
  }

  private static void assertRefused(
    WP_CheckRegistration.Result result,
    String expected
  ) {
    Assert.isFalse(result.isSuccess, 'Must be refused');
    Assert.areEqual(expected, result.errorMessage, 'Reason');
    Assert.areEqual('', result.summary, 'Nothing to confirm');
  }

  @IsTest
  static void shouldShowAllDetails_WhenRegistrationIsValid() {
    Test.startTest();
    WP_CheckRegistration.Result result = checkKettle(' wpt-0001-a ');
    Test.stopTest();
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Assert.areEqual(
      'Product: Example Testkettle (WPT-KETTLE-1)\nSerial number: WPT-0001-A\nPurchase date: ' +
        WP_Text.formatDate(TODAY.addDays(-10)) +
        '\nRegistered to: Ann Example-Owner',
      result.summary,
      'Summary'
    );
    Assert.areEqual(0, [SELECT COUNT() FROM Asset], 'A check saves nothing');
  }

  @IsTest
  static void shouldSaveAsset_WhenCustomerAgreed() {
    Contact owner = WP_TestData.getOwner();
    WP_CheckRegistration.Result checked = checkKettle(WP_TestData.SERIAL);
    Test.startTest();
    WP_RegisterProduct.Result result = save(
      WP_TestData.askSave(owner.Id, checked)
    );
    Test.stopTest();
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Assert.areEqual(
      'Registered Example Testkettle with serial number WPT-0001-A.',
      result.message,
      'Message'
    );
    Asset saved = [
      SELECT
        ContactId,
        AccountId,
        Product2Id,
        SerialNumber,
        WP_Serial_Key__c,
        PurchaseDate,
        Status
      FROM Asset
    ];
    Assert.areEqual(owner.Id, saved.ContactId, 'Contact');
    Assert.areEqual(owner.AccountId, saved.AccountId, 'Account');
    Assert.areEqual(checked.productId, saved.Product2Id, 'Product');
    Assert.areEqual('WPT-0001-A', saved.SerialNumber, 'Serial number');
    Assert.areEqual('WPT0001A', saved.WP_Serial_Key__c, 'Serial key');
    Assert.areEqual(TODAY.addDays(-10), saved.PurchaseDate, 'Purchase date');
    Assert.areEqual('Registered', saved.Status, 'Status');
  }

  @IsTest
  static void shouldFindProduct_WhenCodeIsGiven() {
    WP_CheckRegistration.Result result = check(
      WP_TestData.getOwner().Id,
      'wpt-lamp-s',
      WP_TestData.SERIAL,
      BOUGHT
    );
    Assert.areEqual(
      WP_TestData.getProduct('WPT-LAMP-S').Id,
      result.productId,
      'Product'
    );
  }

  @IsTest
  static void shouldFindProduct_WhenOnePartialNameMatches() {
    WP_CheckRegistration.Result result = check(
      WP_TestData.getOwner().Id,
      'testkettle',
      WP_TestData.SERIAL,
      BOUGHT
    );
    Assert.areEqual(
      WP_TestData.getProduct(WP_TestData.PRODUCT_CODE).Id,
      result.productId,
      'Product'
    );
  }

  @IsTest
  static void shouldFindProduct_WhenASuggestionIsRepeated() {
    WP_CheckRegistration.Result result = check(
      WP_TestData.getOwner().Id,
      'Example Testlamp Large (WPT-LAMP-L)',
      WP_TestData.SERIAL,
      BOUGHT
    );
    Assert.areEqual(
      WP_TestData.getProduct('WPT-LAMP-L').Id,
      result.productId,
      'Product'
    );
  }

  @IsTest
  static void shouldAskWhichOne_WhenSeveralProductsMatch() {
    assertRefused(
      check(WP_TestData.getOwner().Id, 'testlamp', WP_TestData.SERIAL, BOUGHT),
      'Several products match. Which one is it: Example Testlamp Large (WPT-LAMP-L); Example Testlamp Small (WPT-LAMP-S)?'
    );
  }

  @IsTest
  static void shouldRefuse_WhenProductIsInactiveUnknownOrAWildcard() {
    for (
      String product : new List<String>{
        'Example Testradio',
        'Example Unicorn',
        '%%%',
        '___'
      }
    ) {
      assertRefused(
        check(WP_TestData.getOwner().Id, product, WP_TestData.SERIAL, BOUGHT),
        'No product with that name or code was found in our catalogue. Check the name or code on the product or the receipt.'
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenPurchaseDateIsInTheFuture() {
    assertRefused(
      check(
        WP_TestData.getOwner().Id,
        WP_TestData.PRODUCT_NAME,
        WP_TestData.SERIAL,
        String.valueOf(TODAY.addDays(1))
      ),
      'The purchase date can\'t be in the future. Today is ' +
        WP_Text.formatDate(TODAY) +
        '.'
    );
  }

  @IsTest
  static void shouldAccept_WhenBoughtToday() {
    Assert.isTrue(
      check(
          WP_TestData.getOwner().Id,
          WP_TestData.PRODUCT_NAME,
          WP_TestData.SERIAL,
          String.valueOf(TODAY)
        )
        .isSuccess,
      'Today is allowed'
    );
  }

  @IsTest
  static void shouldRefuse_WhenPurchaseDateIsTooLongAgo() {
    assertRefused(
      check(
        WP_TestData.getOwner().Id,
        WP_TestData.PRODUCT_NAME,
        WP_TestData.SERIAL,
        '1926-01-05'
      ),
      'The purchase date is too long ago. Check the year.'
    );
  }

  @IsTest
  static void shouldRefuse_WhenPurchaseDateIsNotARealDay() {
    for (
      String wrong : new List<String>{ '2025-02-30', '2025-13-01', 'last week' }
    ) {
      assertRefused(
        check(
          WP_TestData.getOwner().Id,
          WP_TestData.PRODUCT_NAME,
          WP_TestData.SERIAL,
          wrong
        ),
        'The purchase date was not clear. Give the day, month and year.'
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenSerialNumberIsNotUsable() {
    for (
      String wrong : new List<String>{ 'A-1', 'Not given', 'AB<b>123', '-1234' }
    ) {
      assertRefused(
        checkKettle(wrong),
        'That does not look like a serial number. It should have 4 to 60 letters and digits, with at least one digit.'
      );
    }
  }

  @IsTest
  static void shouldListWhatIsMissing_WhenDetailsAreBlank() {
    assertRefused(
      check(WP_TestData.getOwner().Id, null, '', ' '),
      'Still needed: the product name or code, the serial number, the purchase date.'
    );
  }

  @IsTest
  static void shouldSayAlreadyRegistered_WhenSerialIsTheCustomersOwn() {
    WP_TestData.createKettle(
      WP_TestData.getOwner().Id,
      'WPT0001A',
      TODAY.addDays(-3)
    );
    assertRefused(
      checkKettle('wpt-0001-a'),
      'You have already registered serial number WPT-0001-A.'
    );
  }

  @IsTest
  static void shouldFindDuplicate_WhenStoredWithOtherPunctuation() {
    WP_TestData.createKettle(
      WP_TestData.getOwner().Id,
      'WPT 0001/A',
      TODAY.addDays(-3)
    );
    assertRefused(
      checkKettle('wpt0001a'),
      'You have already registered serial number WPT0001A.'
    );
  }

  @IsTest
  static void shouldAllowSimilarSerial_WhenOnlyThePatternMatches() {
    WP_TestData.createKettle(
      WP_TestData.getOther().Id,
      'WPT-9-0001-A',
      TODAY.addDays(-3)
    );
    Assert.isTrue(
      checkKettle(WP_TestData.SERIAL).isSuccess,
      'A different serial number does not block'
    );
  }

  @IsTest
  static void shouldNotRevealOwner_WhenSerialBelongsToSomeoneElse() {
    WP_TestData.createKettle(
      WP_TestData.getOther().Id,
      WP_TestData.SERIAL,
      TODAY.addDays(-3)
    );
    assertRefused(
      checkKettle(WP_TestData.SERIAL),
      'This registration could not be completed here. A person can look into it.'
    );
  }

  @IsTest
  static void shouldNeedAPerson_WhenSerialIsOnAnAssetWithoutContact() {
    WP_TestData.createKettle(null, WP_TestData.SERIAL, null);
    assertRefused(
      checkKettle(WP_TestData.SERIAL),
      WP_RegistrationChecker.NEEDS_PERSON
    );
  }

  @IsTest
  static void shouldRefuse_WhenContactIsMissingOrWrong() {
    for (
      String wrong : new List<String>{
        null,
        'not an id',
        WP_TestData.getOwner().AccountId
      }
    ) {
      assertRefused(
        check(wrong, WP_TestData.PRODUCT_NAME, WP_TestData.SERIAL, BOUGHT),
        WP_Text.NO_CUSTOMER
      );
    }
  }

  @IsTest
  static void shouldNeedAPerson_WhenContactHasNoAccount() {
    Contact loner = new Contact(LastName = 'Example-Loner');
    insert loner;
    assertRefused(
      check(loner.Id, WP_TestData.PRODUCT_NAME, WP_TestData.SERIAL, BOUGHT),
      WP_RegistrationChecker.NEEDS_PERSON
    );
  }

  @IsTest
  static void shouldSaveOnce_WhenTheSameSaveRunsTwice() {
    Contact owner = WP_TestData.getOwner();
    WP_RegisterProduct.Request request = WP_TestData.askSave(
      owner.Id,
      checkKettle(WP_TestData.SERIAL)
    );
    Assert.isTrue(save(request).isSuccess, 'First save');
    WP_RegisterProduct.Result second = save(request);
    Assert.isFalse(second.isSuccess, 'Second save');
    Assert.areEqual(
      'You have already registered serial number WPT-0001-A.',
      second.errorMessage,
      'Reason'
    );
    Assert.areEqual(1, [SELECT COUNT() FROM Asset], 'One asset');
  }

  @IsTest
  static void shouldSaveNothing_WhenSomeoneElseRegisteredMeanwhile() {
    WP_RegisterProduct.Request request = WP_TestData.askSave(
      WP_TestData.getOwner().Id,
      checkKettle(WP_TestData.SERIAL)
    );
    WP_TestData.createKettle(
      WP_TestData.getOther().Id,
      WP_TestData.SERIAL,
      TODAY
    );
    WP_RegisterProduct.Result result = save(request);
    Assert.isFalse(result.isSuccess, 'Refused');
    Assert.areEqual(
      WP_RegistrationChecker.NEEDS_PERSON,
      result.errorMessage,
      'Neutral reason'
    );
  }

  @IsTest
  static void shouldSaveNothing_WhenDetailsDifferFromWhatWasAgreed() {
    WP_RegisterProduct.Request request = WP_TestData.askSave(
      WP_TestData.getOwner().Id,
      checkKettle(WP_TestData.SERIAL)
    );
    request.serialNumber = 'WPT-0002-B';
    WP_RegisterProduct.Result result = save(request);
    Assert.isFalse(result.isSuccess, 'Refused');
    Assert.areEqual(
      'Something changed since you agreed. Please check the details again.',
      result.errorMessage,
      'Reason'
    );
    Assert.areEqual(0, [SELECT COUNT() FROM Asset], 'Nothing saved');
  }

  @IsTest
  static void shouldBlockSecondAsset_WhenSerialKeyIsTaken() {
    Contact owner = WP_TestData.getOwner();
    insert new Asset(
      Name = 'First',
      ContactId = owner.Id,
      WP_Serial_Key__c = 'WPT0001A'
    );
    Database.SaveResult second = Database.insert(
      new Asset(
        Name = 'Second',
        ContactId = owner.Id,
        WP_Serial_Key__c = 'wpt0001a'
      ),
      false
    );
    Assert.areEqual(
      StatusCode.DUPLICATE_VALUE,
      second.getErrors()[0].getStatusCode(),
      'The database refuses it'
    );
  }

  @IsTest
  static void shouldRegisterAll_WhenCalledInBulk() {
    Contact owner = WP_TestData.getOwner();
    List<WP_CheckRegistration.Request> checks = new List<WP_CheckRegistration.Request>();
    for (Integer i = 0; i < WP_TestData.BULK_SIZE; i++) {
      checks.add(
        WP_TestData.askRegistration(
          owner.Id,
          WP_TestData.PRODUCT_NAME,
          'BULK-' + (1000 + i),
          BOUGHT
        )
      );
    }
    Test.startTest();
    List<WP_RegisterProduct.Request> saves = new List<WP_RegisterProduct.Request>();
    for (
      WP_CheckRegistration.Result checked : WP_CheckRegistration.execute(checks)
    ) {
      saves.add(WP_TestData.askSave(owner.Id, checked));
    }
    saves.add(saves[0]);
    List<WP_RegisterProduct.Result> results = WP_RegisterProduct.execute(saves);
    Test.stopTest();
    Assert.isTrue(
      results[WP_TestData.BULK_SIZE - 1].isSuccess,
      results[WP_TestData.BULK_SIZE - 1].errorMessage
    );
    Assert.isFalse(
      results[WP_TestData.BULK_SIZE].isSuccess,
      'The repeated serial number is refused'
    );
    Assert.areEqual(
      WP_TestData.BULK_SIZE,
      [SELECT COUNT() FROM Asset],
      'All different ones are saved'
    );
  }

  @IsTest
  static void shouldTellToday_WhenAsked() {
    WP_GetToday.Request request = new WP_GetToday.Request();
    request.dayFormat = 'EEEE d MMMM yyyy';
    WP_GetToday.Result result = WP_GetToday.execute(
      new List<WP_GetToday.Request>{ request }
    )[0];
    Datetime noon = Datetime.newInstance(TODAY, Time.newInstance(12, 0, 0, 0));
    Assert.areEqual(
      noon.format('EEEE d MMMM yyyy') + ' (' + noon.format('yyyy-MM-dd') + ')',
      result.today,
      'Today'
    );
  }
}
