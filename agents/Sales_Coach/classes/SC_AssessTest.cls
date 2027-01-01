/** Tests that feedback rests on the seller's own words and is counted by Apex. */
@IsTest
private class SC_AssessTest {
  private static SC_AssessCall.Request buildRequest(String ratings) {
    SC_AssessCall.Request request = new SC_AssessCall.Request();
    request.transcript = SC_TestData.buildTranscript();
    request.ratings = ratings;
    request.strength = 'You opened clearly.';
    request.nextStep = 'Propose a date.';
    request.linesToCheck = 'none';
    request.earlierTries = '0';
    return request;
  }

  private static SC_AssessCall.Result assess(SC_AssessCall.Request request) {
    return SC_AssessCall.execute(new List<SC_AssessCall.Request>{ request })[0];
  }

  private static String rate(String openingQuote, String stepLevel) {
    return JSON.serialize(
      new List<Map<String, String>>{
        SC_TestData.buildRating('opening', 'shown', openingQuote),
        SC_TestData.buildRating('Next_Step', stepLevel, ''),
        SC_TestData.buildRating('Questions', 'Not shown', '')
      }
    );
  }

  @IsTest
  static void shouldWriteFeedback_WhenQuotesAreReal() {
    SC_TestData.useContent();
    Test.startTest();
    SC_AssessCall.Result result = assess(
      buildRequest(SC_TestData.buildRatings())
    );
    Test.stopTest();
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    Assert.areEqual(
      'This is practice feedback from an AI, not a performance review. It can be wrong.\n' +
        'Shown 1, partly shown 1, not shown 1, of 3 criteria.\n' +
        '- Opening: Shown. You said: "' +
        SC_TestData.OPENING_QUOTE +
        '"\n- Next step: Partly shown. You said: "' +
        SC_TestData.PARTLY_QUOTE +
        '" What good looks like: Proposes a date.\n' +
        '- Questions: Not shown. What good looks like: Asks open questions.\n' +
        'Went well: You opened clearly.\nTry next time: Propose a date.',
      result.feedbackText,
      'Complete feedback'
    );
  }

  @IsTest
  static void shouldAskAgain_WhenQuoteIsInventedOnFirstTry() {
    SC_TestData.useContent();
    Test.startTest();
    SC_AssessCall.Result result = assess(
      buildRequest(rate('I am the best seller', 'Not shown'))
    );
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'An invented quote is refused');
    Assert.isTrue(
      result.errorMessage.contains('exact words: Opening.'),
      result.errorMessage
    );
  }

  @IsTest
  static void shouldMarkNotShown_WhenQuoteIsInventedAgain() {
    SC_TestData.useContent();
    SC_AssessCall.Request request = buildRequest(
      rate('I am the best seller', 'Not shown')
    );
    request.earlierTries = '1';
    Test.startTest();
    SC_AssessCall.Result result = assess(request);
    Test.stopTest();
    Assert.isTrue(
      result.feedbackText.contains(
        'Shown 0, partly shown 0, not shown 3, of 3 criteria.'
      ),
      'No evidence, no credit: ' + result.feedbackText
    );
    Assert.isFalse(
      result.feedbackText.contains('best seller'),
      'The invented quote is not shown'
    );
  }

  @IsTest
  static void shouldRefuseQuote_WhenOnlyTheBuyerSaidIt() {
    SC_TestData.useContent();
    Test.startTest();
    SC_AssessCall.Result result = assess(
      buildRequest(rate('Too expensive', 'Not shown'))
    );
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'Objections are not the seller\'s words');
  }

  @IsTest
  static void shouldRefuseQuote_WhenItIsOneWordOfAMessage() {
    SC_TestData.useContent();
    Test.startTest();
    SC_AssessCall.Result result = assess(
      buildRequest(rate('Hello', 'Not shown'))
    );
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'One word is no evidence');
  }

  @IsTest
  static void shouldNameMissingCriterion_WhenLevelIsUnknown() {
    SC_TestData.useContent();
    Test.startTest();
    SC_AssessCall.Result result = assess(
      buildRequest(rate(SC_TestData.OPENING_QUOTE, 'Excellent'))
    );
    Test.stopTest();
    Assert.isTrue(
      result.errorMessage.endsWith('Missing or wrong: Next_Step'),
      result.errorMessage
    );
  }

  @IsTest
  static void shouldExplain_WhenRatingsAreNotReadable() {
    SC_TestData.useContent();
    Test.startTest();
    SC_AssessCall.Result result = assess(buildRequest('[{"criterion": }]'));
    Test.stopTest();
    Assert.isTrue(
      result.errorMessage.startsWith('The ratings could not be read.'),
      result.errorMessage
    );
  }

  @IsTest
  static void shouldLeaveOutNotes_WhenThereAreNone() {
    SC_TestData.useContent();
    SC_AssessCall.Request request = buildRequest(SC_TestData.buildRatings());
    request.strength = 'None.';
    request.nextStep = null;
    Test.startTest();
    SC_AssessCall.Result result = assess(request);
    Test.stopTest();
    Assert.isTrue(
      result.feedbackText.endsWith(
        'What good looks like: Asks open questions.'
      ),
      'No empty notes: ' + result.feedbackText
    );
  }

  @IsTest
  static void shouldGiveNoFeedback_WhenSellerSaidNothing() {
    SC_TestData.useContent();
    SC_AssessCall.Request request = buildRequest(SC_TestData.buildRatings());
    request.transcript = '';
    Test.startTest();
    SC_AssessCall.Result result = assess(request);
    Test.stopTest();
    Assert.isTrue(
      result.errorMessage.contains('nothing to give feedback on'),
      result.errorMessage
    );
  }

  @IsTest
  static void shouldFlagOnlyRealLines_WhenClaimsNeedChecking() {
    SC_TestData.useContent();
    SC_AssessCall.Request request = buildRequest(SC_TestData.buildRatings());
    request.linesToCheck = JSON.serialize(
      new List<String>{ SC_TestData.PARTLY_QUOTE, 'We guarantee savings' }
    );
    Test.startTest();
    SC_AssessCall.Result result = assess(request);
    Test.stopTest();
    Assert.isTrue(
      result.feedbackText.endsWith('"' + SC_TestData.PARTLY_QUOTE + '"'),
      'Only what was really said: ' + result.feedbackText
    );
  }

  @IsTest
  static void shouldIgnoreLinesToCheck_WhenNotReadable() {
    SC_TestData.useContent();
    SC_AssessCall.Request request = buildRequest(SC_TestData.buildRatings());
    request.linesToCheck = '[broken';
    Test.startTest();
    SC_AssessCall.Result unclosed = assess(request);
    request.linesToCheck = '[broken]';
    SC_AssessCall.Result invalid = assess(request);
    Test.stopTest();
    Assert.isTrue(unclosed.isSuccess, 'Feedback is still given');
    Assert.isTrue(invalid.isSuccess, 'Feedback is still given');
  }

  @IsTest
  static void shouldAssessEach_WhenManyRequests() {
    SC_TestData.useContent();
    List<SC_AssessCall.Request> requests = new List<SC_AssessCall.Request>();
    for (Integer i = 0; i < 251; i++) {
      requests.add(buildRequest(SC_TestData.buildRatings()));
    }
    Test.startTest();
    Integer successes = 0;
    for (SC_AssessCall.Result result : SC_AssessCall.execute(requests)) {
      successes += result.isSuccess ? 1 : 0;
    }
    Test.stopTest();
    Assert.areEqual(251, successes, 'All calls assessed');
  }
}
