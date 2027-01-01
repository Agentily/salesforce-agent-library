/** Tests for checking and opening a warranty claim. */
@IsTest
private class WP_ClaimTest {
  private static final Date TODAY = Date.today();

  @TestSetup
  static void createRecords() {
    WP_TestData.createBase();
    WP_TestData.createKettle(
      WP_TestData.getOwner().Id,
      WP_TestData.SERIAL,
      TODAY.addDays(-10)
    );
  }

  private static WP_CheckClaim.Result check(
    String customerId,
    String productRef,
    String problem
  ) {
    WP_TestData.useKettleTerm();
    return WP_CheckClaim.execute(
      new List<WP_CheckClaim.Request>{
        WP_TestData.askClaim(customerId, productRef, problem)
      }
    )[0];
  }

  private static WP_CheckClaim.Result checkOwn() {
    return check(WP_TestData.getOwner().Id, '1', WP_TestData.PROBLEM);
  }

  private static WP_OpenClaim.Result open(WP_OpenClaim.Request request) {
    return WP_OpenClaim.execute(new List<WP_OpenClaim.Request>{ request })[0];
  }

  private static void assertRefused(
    WP_CheckClaim.Result result,
    String expected
  ) {
    Assert.isFalse(result.isSuccess, 'Must be refused');
    Assert.areEqual(expected, result.errorMessage, 'Reason');
    Assert.areEqual('', result.summary, 'Nothing to confirm');
  }

  @IsTest
  static void shouldShowAllDetails_WhenClaimIsValid() {
    WP_CheckClaim.Result result = checkOwn();
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Assert.areEqual(
      'Product: Example Testkettle (WPT-KETTLE-1)\nSerial number: WPT-0001-A\nPurchase date: ' +
        WP_Text.formatDate(TODAY.addDays(-10)) +
        '\nWarranty: covered until ' +
        WP_Text.formatDate(TODAY.addDays(-10).addMonths(12)) +
        '\nProblem: It no longer heats up.',
      result.summary,
      'Summary'
    );
    Assert.areEqual(0, [SELECT COUNT() FROM Case], 'A check saves nothing');
  }

  @IsTest
  static void shouldOpenLinkedCase_WhenCustomerAgreed() {
    Contact owner = WP_TestData.getOwner();
    WP_CheckClaim.Result checked = checkOwn();
    Test.startTest();
    WP_OpenClaim.Result result = open(WP_TestData.askOpen(owner.Id, checked));
    Test.stopTest();
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Case saved = [
      SELECT
        CaseNumber,
        ContactId,
        AccountId,
        AssetId,
        WP_Warranty_Claim__c,
        Description
      FROM Case
    ];
    Assert.areEqual(saved.CaseNumber, result.claimNumber, 'Number');
    Assert.areEqual(owner.Id, saved.ContactId, 'Contact');
    Assert.areEqual(owner.AccountId, saved.AccountId, 'Account');
    Assert.areEqual(checked.assetId, saved.AssetId, 'Product');
    Assert.isTrue(saved.WP_Warranty_Claim__c, 'Marked as a claim');
    Assert.isTrue(
      saved.Description.startsWith(checked.summary),
      'Saves exactly what was shown'
    );
  }

  @IsTest
  static void shouldFindProduct_WhenSerialNumberIsGiven() {
    Assert.isTrue(
      check(WP_TestData.getOwner().Id, 'wpt-0001-a', WP_TestData.PROBLEM)
        .isSuccess,
      'Found by serial number'
    );
  }

  @IsTest
  static void shouldSayNotFound_WhenProductBelongsToSomeoneElse() {
    assertRefused(
      check(WP_TestData.getOther().Id, WP_TestData.SERIAL, WP_TestData.PROBLEM),
      WP_ClaimChecker.NOT_FOUND
    );
  }

  @IsTest
  static void shouldSayNotFound_WhenProductIsNotInTheList() {
    for (String wrong : new List<String>{ '2', '0', 'NOPE-99', '', null }) {
      assertRefused(
        check(WP_TestData.getOwner().Id, wrong, WP_TestData.PROBLEM),
        WP_ClaimChecker.NOT_FOUND
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenProblemIsMissing() {
    assertRefused(
      check(WP_TestData.getOwner().Id, '1', ' '),
      'Still needed: what is wrong with the product.'
    );
  }

  @IsTest
  static void shouldRefuse_WhenProblemIsTooLong() {
    assertRefused(
      check(WP_TestData.getOwner().Id, '1', 'x'.repeat(2001)),
      'The description of the problem is too long. Keep it under 2,000 characters.'
    );
  }

  @IsTest
  static void shouldOfferAPerson_WhenProductIsOutOfCover() {
    Contact owner = WP_TestData.getOwner();
    Date purchased = TODAY.addYears(-3);
    WP_TestData.createKettle(owner.Id, 'OLD-1', purchased);
    assertRefused(
      check(owner.Id, 'OLD-1', WP_TestData.PROBLEM),
      'Example Testkettle (WPT-KETTLE-1): not covered, the warranty ended on ' +
        WP_Text.formatDate(purchased.addMonths(12)) +
        '. A claim can\'t be opened here, but a person can look at it and decide.'
    );
  }

  @IsTest
  static void shouldOfferAPerson_WhenCoverCannotBeConfirmed() {
    WP_TestData.useTerms(new List<WP_Warranty_Term__mdt>());
    WP_CheckClaim.Result result = WP_CheckClaim.execute(
      new List<WP_CheckClaim.Request>{
        WP_TestData.askClaim(
          WP_TestData.getOwner().Id,
          '1',
          WP_TestData.PROBLEM
        )
      }
    )[0];
    assertRefused(
      result,
      'Example Testkettle (WPT-KETTLE-1): cover can\'t be confirmed, because no clear warranty terms are set up for this product. A claim can\'t be opened here, but a person can look at it and decide.'
    );
  }

  @IsTest
  static void shouldOpenOnce_WhenTheSameSaveRunsTwice() {
    Contact owner = WP_TestData.getOwner();
    WP_OpenClaim.Request request = WP_TestData.askOpen(owner.Id, checkOwn());
    WP_OpenClaim.Result first = open(request);
    WP_OpenClaim.Result second = open(request);
    Assert.isTrue(first.isSuccess, first.errorMessage);
    Assert.isFalse(second.isSuccess, 'Second claim');
    Assert.areEqual(
      'There is already an open warranty claim ' +
        first.claimNumber +
        ' for Example Testkettle (WPT-KETTLE-1).',
      second.errorMessage,
      'Reason'
    );
    Assert.areEqual(1, [SELECT COUNT() FROM Case], 'One case');
  }

  @IsTest
  static void shouldHideClaimNumber_WhenSomeoneElseOpenedIt() {
    Asset kettle = [SELECT Id FROM Asset LIMIT 1];
    insert new Case(
      AssetId = kettle.Id,
      ContactId = WP_TestData.getOther().Id,
      WP_Warranty_Claim__c = true
    );
    assertRefused(
      checkOwn(),
      'There is already an open warranty claim for Example Testkettle (WPT-KETTLE-1).'
    );
  }

  @IsTest
  static void shouldAllowNewClaim_WhenTheEarlierOneIsClosed() {
    String closed = [
      SELECT ApiName
      FROM CaseStatus
      WHERE IsClosed = TRUE
      LIMIT 1
    ]
    .ApiName;
    insert new Case(
      AssetId = [SELECT Id FROM Asset LIMIT 1]
      .Id,
      ContactId = WP_TestData.getOwner().Id,
      WP_Warranty_Claim__c = true,
      Status = closed
    );
    Assert.isTrue(checkOwn().isSuccess, 'A closed claim does not block');
  }

  @IsTest
  static void shouldShowOpenClaim_WhenProductsAreListed() {
    Contact owner = WP_TestData.getOwner();
    WP_OpenClaim.Result opened = open(
      WP_TestData.askOpen(owner.Id, checkOwn())
    );
    WP_GetMyProducts.Request request = new WP_GetMyProducts.Request();
    request.contactId = owner.Id;
    Assert.isTrue(
      WP_GetMyProducts.execute(new List<WP_GetMyProducts.Request>{ request })[0]
        .products.contains(
          ', has an open warranty claim ' + opened.claimNumber + '.'
        ),
      'The list shows the claim'
    );
  }

  @IsTest
  static void shouldSaveNothing_WhenDetailsDifferFromWhatWasAgreed() {
    WP_OpenClaim.Request request = WP_TestData.askOpen(
      WP_TestData.getOwner().Id,
      checkOwn()
    );
    request.problem = 'Something else';
    WP_OpenClaim.Result result = open(request);
    Assert.isFalse(result.isSuccess, 'Refused');
    Assert.areEqual(
      'Something changed since you agreed. Please check the details again.',
      result.errorMessage,
      'Reason'
    );
    Assert.areEqual(0, [SELECT COUNT() FROM Case], 'Nothing saved');
  }

  @IsTest
  static void shouldSaveNothing_WhenProductIsNoLongerTheCustomers() {
    WP_OpenClaim.Request request = WP_TestData.askOpen(
      WP_TestData.getOwner().Id,
      checkOwn()
    );
    update new Asset(
      Id = request.assetId,
      ContactId = WP_TestData.getOther().Id
    );
    WP_OpenClaim.Result result = open(request);
    Assert.areEqual(WP_ClaimChecker.NOT_FOUND, result.errorMessage, 'Reason');
    Assert.areEqual(0, [SELECT COUNT() FROM Case], 'Nothing saved');
  }

  @IsTest
  static void shouldOpenOneClaim_WhenCalledInBulkForOneProduct() {
    Contact owner = WP_TestData.getOwner();
    WP_TestData.useKettleTerm();
    List<WP_CheckClaim.Request> checks = new List<WP_CheckClaim.Request>();
    for (Integer i = 0; i < WP_TestData.BULK_SIZE; i++) {
      checks.add(WP_TestData.askClaim(owner.Id, '1', WP_TestData.PROBLEM));
    }
    Test.startTest();
    List<WP_OpenClaim.Request> saves = new List<WP_OpenClaim.Request>();
    for (WP_CheckClaim.Result checked : WP_CheckClaim.execute(checks)) {
      saves.add(WP_TestData.askOpen(owner.Id, checked));
    }
    List<WP_OpenClaim.Result> results = WP_OpenClaim.execute(saves);
    Test.stopTest();
    Assert.isTrue(results[0].isSuccess, results[0].errorMessage);
    Assert.isFalse(results[250].isSuccess, 'Repeats are refused');
    Assert.areEqual(1, [SELECT COUNT() FROM Case], 'One case');
  }
}
