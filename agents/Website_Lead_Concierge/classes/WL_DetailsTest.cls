/** Tests for the answer, status and detail-check actions of Website_Lead_Concierge. */
@IsTest
private class WL_DetailsTest {
  private static final Integer BULK_SIZE = 251;

  private static WL_CheckDetails.Result check(
    String fullName,
    String company,
    String email
  ) {
    WL_CheckDetails.Request request = new WL_CheckDetails.Request();
    request.fullName = fullName;
    request.company = company;
    request.email = email;
    return WL_CheckDetails.execute(
      new List<WL_CheckDetails.Request>{ request }
    )[0];
  }

  private static WL_GetStatus.Result getStatus() {
    return WL_GetStatus.execute(
      new List<WL_GetStatus.Request>{ new WL_GetStatus.Request() }
    )[0];
  }

  private static WL_GetAnswers.Result getAnswers(String maxAnswers) {
    WL_GetAnswers.Request request = new WL_GetAnswers.Request();
    request.maxAnswers = maxAnswers;
    return WL_GetAnswers.execute(new List<WL_GetAnswers.Request>{ request })[0];
  }

  private static void useAnswers(Boolean isSample) {
    WL_GetAnswers.approvedAnswers = new List<WL_Answer__mdt>{
      new WL_Answer__mdt(
        Question__c = 'What is it?',
        Answer__c = 'A test product.',
        Is_Sample__c = isSample
      ),
      new WL_Answer__mdt(
        Question__c = 'Is it new?',
        Answer__c = 'Yes.',
        Is_Sample__c = isSample
      ),
      new WL_Answer__mdt(Question__c = 'Not answered', Is_Sample__c = isSample)
    };
  }

  // ---- Answers ----

  @IsTest
  static void shouldReturnOnlyFinishedAnswers_WhenAnswersExist() {
    useAnswers(false);
    WL_GetAnswers.Result result = getAnswers(null);
    Assert.isTrue(result.isSuccess, 'Two answers are finished');
    Assert.areEqual(
      '- What is it?\n  A test product.\n- Is it new?\n  Yes.',
      result.answers,
      'Questions without an answer are left out'
    );
  }

  @IsTest
  static void shouldLabelSamples_WhenAnswerIsSample() {
    useAnswers(true);
    Assert.areEqual(
      '- What is it?\n  [SAMPLE] A test product.',
      getAnswers('1').answers,
      'A sample is labelled, and the limit is kept'
    );
  }

  @IsTest
  static void shouldFail_WhenThereAreNoAnswers() {
    WL_GetAnswers.approvedAnswers = new List<WL_Answer__mdt>();
    WL_GetAnswers.Result result = getAnswers('40');
    Assert.isFalse(result.isSuccess, 'There is nothing to answer from');
    Assert.areEqual(
      'There are no approved answers yet.',
      result.errorMessage,
      'The reason is given'
    );
  }

  @IsTest
  static void shouldNotCutLongAnswers_WhenReadFromMetadata() {
    List<WL_Answer__mdt> stored = [
      SELECT Answer__c
      FROM WL_Answer__mdt
      WHERE Active__c = TRUE
      ORDER BY MasterLabel
      LIMIT 60
    ];
    List<WL_Answer__mdt> read = WL_SystemAccess.getActiveAnswers(60);
    Assert.areEqual(stored.size(), read.size(), 'Every active answer is read');
    for (Integer i = 0; i < stored.size(); i++) {
      Assert.areEqual(
        stored[i].Answer__c,
        read[i].Answer__c,
        'The whole text is read'
      );
    }
  }

  // ---- Checking details ----

  @IsTest
  static void shouldRefuse_WhenEmailIsInvalid() {
    WL_TestData.configure();
    for (
      String email : new List<String>{
        'plain',
        'a@b',
        'a b@example.com',
        'a..b@example.com',
        'a@example.com, c@example.com',
        'x'.repeat(80) + '@example.com'
      }
    ) {
      WL_CheckDetails.Result result = check('Ann Test', 'Example', email);
      Assert.isFalse(result.isSuccess, 'Should be refused: ' + email);
      Assert.areEqual(
        'That does not look like a valid email address. Please check it.',
        result.errorMessage,
        'Reason for: ' + email
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenNameHasFormulaLinkOrMarkup() {
    WL_TestData.configure();
    for (
      String fullName : new List<String>{
        '=HYPERLINK(1)',
        '<script>',
        'http://example.com',
        'a'.repeat(81)
      }
    ) {
      Assert.isFalse(
        check(fullName, 'Example', 'a@example.com').isSuccess,
        'Should be refused: ' + fullName
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenCompanyHasFormulaOrLink() {
    WL_TestData.configure();
    for (
      String company : new List<String>{
        '=1+1',
        'www.example.com',
        'Buy//now',
        'a'.repeat(121)
      }
    ) {
      Assert.isFalse(
        check('Ann Test', company, 'a@example.com').isSuccess,
        'Should be refused: ' + company
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenDetailIsMissing() {
    WL_TestData.configure();
    Assert.areEqual(
      'A name, a company and an email address are all needed.',
      check('Ann Test', 'None', 'a@example.com').errorMessage,
      'The word None counts as blank'
    );
  }

  @IsTest
  static void shouldAccept_WhenNameHasAccents() {
    WL_TestData.configure();
    WL_CheckDetails.Result result = check(
      ' Zoë  O’Neil-Test ',
      '3 Example',
      'Zoe@Example.com'
    );
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Assert.areEqual(
      'Name: Zoë O’Neil-Test\nCompany: 3 Example\nEmail: zoe@example.com',
      result.summary,
      'Details are tidied, and unanswered questions are left out'
    );
    Assert.areEqual(
      WL_TestData.CONSENT,
      result.consentText,
      'The consent wording is returned'
    );
  }

  @IsTest
  static void shouldShortenOptionalAnswers_WhenTooLong() {
    WL_TestData.configure();
    WL_CheckDetails.Request request = new WL_CheckDetails.Request();
    request.fullName = 'Ann Test';
    request.company = 'Example';
    request.email = 'a@example.com';
    request.need = 'n'.repeat(5000);
    request.companySize = 'line one\nline two';
    WL_CheckDetails.Result result = WL_CheckDetails.execute(
      new List<WL_CheckDetails.Request>{ request }
    )[0];
    Assert.isTrue(result.isSuccess, 'Optional answers never block');
    Assert.areEqual(300, result.checkedNeed.length(), 'Shortened');
    Assert.areEqual('line one line two', result.checkedSize, 'On one line');
  }

  @IsTest
  static void shouldRefuse_WhenConsentTextIsBlank() {
    WL_TestData.configure();
    WL_Rules.setting.Consent_Text__c = ' ';
    Assert.areEqual(
      'Contact details cannot be taken right now.',
      check('Ann Test', 'Example', 'a@example.com').errorMessage,
      'No internals are shown'
    );
  }

  // ---- Status ----

  @IsTest
  static void shouldBeOpen_WhenConfigured() {
    WL_TestData.configure();
    WL_GetStatus.Result result = getStatus();
    Assert.isTrue(result.detailsOpen, 'Details can be taken');
    Assert.isTrue(result.meetingsOpen, 'Meetings can be booked');
  }

  @IsTest
  static void shouldCloseEverything_WhenSettingsAreEmpty() {
    WL_Rules.setting = new WL_Setting__mdt();
    WL_GetStatus.Result result = getStatus();
    Assert.isFalse(result.detailsOpen, 'No consent wording, no details');
    Assert.isFalse(result.meetingsOpen, 'No calendar owner, no meetings');
  }

  @IsTest
  static void shouldCheckAll_WhenCalledInBulk() {
    WL_TestData.configure();
    List<WL_CheckDetails.Request> requests = new List<WL_CheckDetails.Request>();
    for (Integer i = 0; i < BULK_SIZE; i++) {
      WL_CheckDetails.Request request = new WL_CheckDetails.Request();
      request.fullName = 'Ann Test';
      request.company = 'Example';
      request.email = Math.mod(i, 2) == 0 ? 'a@example.com' : 'wrong';
      requests.add(request);
    }
    Test.startTest();
    List<WL_CheckDetails.Result> results = WL_CheckDetails.execute(requests);
    Test.stopTest();
    Assert.areEqual(BULK_SIZE, results.size(), 'One result per request');
    Assert.isTrue(results[250].isSuccess, 'Results stay in order');
    Assert.isFalse(results[249].isSuccess, 'Results stay in order');
  }
}
