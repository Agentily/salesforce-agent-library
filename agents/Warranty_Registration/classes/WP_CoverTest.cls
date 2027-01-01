/** Tests for warranty terms, end dates and the product list. */
@IsTest
private class WP_CoverTest {
  private static final Date TODAY = Date.today();
  private static final String NO_TERM = 'cover can\'t be confirmed, because no clear warranty terms are set up for this product';
  private static final String NO_DATE = 'cover can\'t be confirmed, because there is no usable purchase date on record';

  @TestSetup
  static void createRecords() {
    WP_TestData.createBase();
  }

  private static WP_WarrantyTerms.Cover getKettleCover(Date purchaseDate) {
    return WP_WarrantyTerms.getCover(
      new Product2(
        ProductCode = WP_TestData.PRODUCT_CODE,
        Family = 'Testkitchen'
      ),
      purchaseDate
    );
  }

  private static WP_GetMyProducts.Result getProducts(String customerId) {
    WP_GetMyProducts.Request request = new WP_GetMyProducts.Request();
    request.contactId = customerId;
    return WP_GetMyProducts.execute(
      new List<WP_GetMyProducts.Request>{ request }
    )[0];
  }

  @IsTest
  static void shouldBeCovered_WhenTodayIsTheLastDay() {
    WP_TestData.useKettleTerm();
    Date purchased = TODAY.addMonths(-12);
    WP_WarrantyTerms.Cover cover = getKettleCover(purchased);
    Assert.areEqual(purchased.addMonths(12), cover.endDate, 'End date');
    Assert.areEqual(
      purchased.addMonths(12) >= TODAY,
      cover.isCovered,
      'The last day counts'
    );
  }

  @IsTest
  static void shouldNotBeCovered_WhenTheWarrantyEndedYesterday() {
    WP_TestData.useKettleTerm();
    Date purchased = TODAY.addDays(-1).addMonths(-12);
    WP_WarrantyTerms.Cover cover = getKettleCover(purchased);
    Assert.isTrue(cover.isConfirmed, 'Confirmed');
    Assert.isFalse(cover.isCovered, 'Not covered');
    Assert.areEqual(
      'not covered, the warranty ended on ' +
      WP_Text.formatDate(purchased.addMonths(12)),
      cover.summary,
      'Summary'
    );
  }

  @IsTest
  static void shouldEndOnLastDayOfMonth_WhenTheDayDoesNotExist() {
    WP_TestData.useTerms(
      new List<WP_Warranty_Term__mdt>{
        WP_TestData.createTerm(WP_TestData.PRODUCT_CODE, null, 6)
      }
    );
    Assert.areEqual(
      Date.newInstance(2024, 2, 29),
      getKettleCover(Date.newInstance(2023, 8, 31)).endDate,
      'End date'
    );
  }

  @IsTest
  static void shouldPreferProductCode_WhenFamilyAlsoMatches() {
    WP_TestData.useTerms(
      new List<WP_Warranty_Term__mdt>{
        WP_TestData.createTerm(null, 'testkitchen', 12),
        WP_TestData.createTerm(WP_TestData.PRODUCT_CODE, null, 36)
      }
    );
    Assert.areEqual(TODAY.addMonths(36), getKettleCover(TODAY).endDate, 'Code');
  }

  @IsTest
  static void shouldUseFamily_WhenNoProductCodeMatches() {
    WP_TestData.useTerms(
      new List<WP_Warranty_Term__mdt>{
        WP_TestData.createTerm(null, 'testkitchen', 12),
        WP_TestData.createTerm('OTHER', null, 36)
      }
    );
    Assert.areEqual(
      TODAY.addMonths(12),
      getKettleCover(TODAY).endDate,
      'Family'
    );
  }

  @IsTest
  static void shouldUseTermForThePurchaseDate_WhenTermsChangedOverTime() {
    WP_Warranty_Term__mdt earlier = WP_TestData.createTerm(
      WP_TestData.PRODUCT_CODE,
      null,
      24
    );
    earlier.Purchased_To__c = Date.newInstance(2025, 6, 30);
    WP_Warranty_Term__mdt later = WP_TestData.createTerm(
      WP_TestData.PRODUCT_CODE,
      null,
      12
    );
    later.Purchased_From__c = Date.newInstance(2025, 7, 1);
    WP_TestData.useTerms(new List<WP_Warranty_Term__mdt>{ earlier, later });
    Assert.areEqual(
      Date.newInstance(2027, 6, 30),
      getKettleCover(Date.newInstance(2025, 6, 30)).endDate,
      'Earlier term'
    );
    Assert.areEqual(
      Date.newInstance(2026, 7, 1),
      getKettleCover(Date.newInstance(2025, 7, 1)).endDate,
      'Later term'
    );
  }

  @IsTest
  static void shouldNotConfirm_WhenNoTermIsSetUp() {
    WP_TestData.useTerms(new List<WP_Warranty_Term__mdt>());
    WP_WarrantyTerms.Cover cover = getKettleCover(TODAY);
    Assert.isFalse(cover.isConfirmed, 'Not confirmed');
    Assert.isFalse(cover.isCovered, 'Not covered');
    Assert.areEqual(NO_TERM, cover.summary, 'Summary');
  }

  @IsTest
  static void shouldNotConfirm_WhenTwoTermsContradict() {
    WP_TestData.useTerms(
      new List<WP_Warranty_Term__mdt>{
        WP_TestData.createTerm(WP_TestData.PRODUCT_CODE, null, 12),
        WP_TestData.createTerm(WP_TestData.PRODUCT_CODE, null, 24)
      }
    );
    Assert.areEqual(NO_TERM, getKettleCover(TODAY).summary, 'Summary');
  }

  @IsTest
  static void shouldNotConfirm_WhenTermHasNoMonths() {
    WP_TestData.useTerms(
      new List<WP_Warranty_Term__mdt>{
        WP_TestData.createTerm(WP_TestData.PRODUCT_CODE, null, 0)
      }
    );
    Assert.areEqual(NO_TERM, getKettleCover(TODAY).summary, 'Summary');
  }

  @IsTest
  static void shouldNotConfirm_WhenPurchaseDateIsMissingOrInTheFuture() {
    WP_TestData.useKettleTerm();
    Assert.areEqual(NO_DATE, getKettleCover(null).summary, 'Missing');
    Assert.areEqual(
      NO_DATE,
      getKettleCover(TODAY.addDays(1)).summary,
      'In the future'
    );
  }

  @IsTest
  static void shouldNotConfirm_WhenAssetHasNoCatalogueProduct() {
    WP_TestData.useKettleTerm();
    Assert.areEqual(
      NO_TERM,
      WP_WarrantyTerms.getCover(null, TODAY).summary,
      'Summary'
    );
  }

  @IsTest
  static void shouldReadTermsFromSetup_WhenNoneAreGivenByTheTest() {
    Assert.areEqual(
      NO_TERM,
      WP_WarrantyTerms.getCover(
          new Product2(ProductCode = 'WPT-' + Crypto.getRandomLong()),
          TODAY
        )
        .summary,
      'An unknown product has no terms'
    );
  }

  @IsTest
  static void shouldListOnlyOwnProducts_WhenOthersExist() {
    WP_TestData.useKettleTerm();
    Contact owner = WP_TestData.getOwner();
    WP_TestData.createKettle(owner.Id, 'OWN-1', TODAY);
    WP_TestData.createKettle(owner.Id, 'OWN-2', TODAY.addYears(-3));
    WP_TestData.createKettle(WP_TestData.getOther().Id, 'OTHER-1', TODAY);
    Test.startTest();
    WP_GetMyProducts.Result result = getProducts(owner.Id);
    Test.stopTest();
    Assert.areEqual(
      '1. Example Testkettle (WPT-KETTLE-1), serial number OWN-1, purchase date ' +
        WP_Text.formatDate(TODAY) +
        ': covered until ' +
        WP_Text.formatDate(TODAY.addMonths(12)) +
        ', terms A.\n2. Example Testkettle (WPT-KETTLE-1), serial number OWN-2, purchase date ' +
        WP_Text.formatDate(TODAY.addYears(-3)) +
        ': not covered, the warranty ended on ' +
        WP_Text.formatDate(TODAY.addYears(-3).addMonths(12)) +
        ', terms A.\nTerms A. Included: Faults in the heating element. Not included: Limescale.',
      result.products,
      'Products'
    );
  }

  @IsTest
  static void shouldSayThereAreMore_WhenListIsCut() {
    WP_TestData.useKettleTerm();
    Contact owner = WP_TestData.getOwner();
    List<Asset> many = new List<Asset>();
    for (Integer i = 0; i <= WP_CustomerProducts.MAX_PRODUCTS; i++) {
      many.add(new Asset(Name = 'Product ' + i, ContactId = owner.Id));
    }
    insert many;
    String products = getProducts(owner.Id).products;
    Assert.isTrue(products.contains('\n20. Product'), 'The 20th is listed');
    Assert.isFalse(products.contains('\n21. Product'), 'The 21st is not');
    Assert.isTrue(products.contains('There are more products.'), 'Says so');
  }

  @IsTest
  static void shouldSayNoProducts_WhenNothingIsRegistered() {
    WP_GetMyProducts.Result result = getProducts(WP_TestData.getOwner().Id);
    Assert.isFalse(result.isSuccess, 'Nothing found');
    Assert.areEqual(
      'You have no registered products yet.',
      result.errorMessage,
      'Reason'
    );
  }

  @IsTest
  static void shouldNotQueryProducts_WhenContactIdIsNotValid() {
    Integer before = Limits.getQueries();
    WP_GetMyProducts.Result result = getProducts('not an id');
    Assert.areEqual(WP_Text.NO_CUSTOMER, result.errorMessage, 'Reason');
    Assert.areEqual(before, Limits.getQueries(), 'No query');
  }

  @IsTest
  static void shouldAnswerAll_WhenCalledInBulk() {
    WP_TestData.useKettleTerm();
    Contact owner = WP_TestData.getOwner();
    WP_TestData.createKettle(owner.Id, 'OWN-1', TODAY);
    List<WP_GetMyProducts.Request> requests = new List<WP_GetMyProducts.Request>();
    for (Integer i = 0; i < WP_TestData.BULK_SIZE; i++) {
      WP_GetMyProducts.Request request = new WP_GetMyProducts.Request();
      request.contactId = owner.Id;
      requests.add(request);
    }
    Test.startTest();
    List<WP_GetMyProducts.Result> results = WP_GetMyProducts.execute(requests);
    Test.stopTest();
    Assert.areEqual(WP_TestData.BULK_SIZE, results.size(), 'One each');
    Assert.isTrue(results[250].products.contains('OWN-1'), 'The last one too');
  }
}
