/** Tests the scenario list, the start of a call, the log and the playbook. */
@IsTest
private class SC_PracticeTest {
  private static SC_LogTurn.Request buildTurn(
    String transcript,
    Integer turns,
    String message
  ) {
    SC_LogTurn.Request request = new SC_LogTurn.Request();
    request.transcript = transcript;
    request.turnCount = String.valueOf(turns);
    request.messageText = message;
    request.objections = 'Too expensive.\nNo time.';
    return request;
  }

  private static SC_LogTurn.Result logTurn(
    String transcript,
    Integer turns,
    String message
  ) {
    return SC_LogTurn.execute(
      new List<SC_LogTurn.Request>{ buildTurn(transcript, turns, message) }
    )[0];
  }

  private static SC_StartPractice.Result start(String scenarioKey) {
    SC_StartPractice.Request request = new SC_StartPractice.Request();
    request.scenarioKey = scenarioKey;
    return SC_StartPractice.execute(
      new List<SC_StartPractice.Request>{ request }
    )[0];
  }

  private static SC_ListScenarios.Result listScenarios(String maximum) {
    SC_ListScenarios.Request request = new SC_ListScenarios.Request();
    request.maxScenarios = maximum;
    return SC_ListScenarios.execute(
      new List<SC_ListScenarios.Request>{ request }
    )[0];
  }

  /** Lists the scenarios for a seller who owns these saved sessions. */
  private static SC_ListScenarios.Result listAsSeller(
    String maximum,
    List<SC_Practice_Session__c> sessions
  ) {
    SC_ListScenarios.Result result;
    System.runAs(SC_TestData.createSeller('lister', true)) {
      insert sessions;
      Test.startTest();
      result = listScenarios(maximum);
      Test.stopTest();
    }
    return result;
  }

  private static SC_GetPlaybook.Result getPlaybook(String content) {
    SC_GetPlaybook.Request request = new SC_GetPlaybook.Request();
    request.content = content;
    return SC_GetPlaybook.execute(
      new List<SC_GetPlaybook.Request>{ request }
    )[0];
  }

  @IsTest
  static void shouldLogExactWords_WhenSellerSpeaks() {
    Test.startTest();
    SC_LogTurn.Result result = logTurn('', 0, 'Hi Dana,\nit\'s Alex.');
    Test.stopTest();
    Assert.areEqual(
      'Seller 1: Hi Dana, it\'s Alex.',
      result.transcript,
      'One line for each message, word for word'
    );
    Assert.areEqual('1', result.turnCount, 'Messages counted');
    Assert.areEqual('none', result.objectionDue, 'No objection yet');
    Assert.isFalse(result.isCallOver, 'The call goes on');
  }

  @IsTest
  static void shouldRaiseObjectionsInOrder_WhenCallGoesOn() {
    String transcript = '';
    List<String> raised = new List<String>();
    Test.startTest();
    for (Integer i = 0; i < 6; i++) {
      SC_LogTurn.Result result = logTurn(transcript, i, 'Message text');
      transcript = result.transcript;
      raised.add(result.objectionDue);
    }
    Test.stopTest();
    Assert.areEqual(
      new List<String>{
        'none',
        'Too expensive.',
        'none',
        'No time.',
        'none',
        'none'
      },
      raised,
      'One objection with every second message, each only once'
    );
    Assert.isTrue(
      transcript.contains(
        'Seller 2: Message text\nBuyer objection after message 2: Too expensive.\nSeller 3:'
      ),
      'The log shows where the objection came: ' + transcript
    );
  }

  @IsTest
  static void shouldEndCall_WhenSellerUsesStopWords() {
    List<String> messages = new List<String>{
      'stop',
      'STOP!',
      'Please stop',
      'ok stop now',
      'Can we stop here?',
      'I\'d like to stop',
      'end practice',
      'End the practice and give me feedback',
      'I want to end this role-play',
      'quit the simulation please',
      'Stop, give me feedback',
      'I\'m done'
    };
    List<SC_LogTurn.Request> requests = new List<SC_LogTurn.Request>();
    for (String message : messages) {
      requests.add(buildTurn('Seller 1: Hello', 1, message));
    }
    Test.startTest();
    List<SC_LogTurn.Result> results = SC_LogTurn.execute(requests);
    Test.stopTest();
    for (Integer i = 0; i < messages.size(); i++) {
      Assert.isTrue(results[i].isCallOver, 'Ends the call: ' + messages[i]);
      Assert.areEqual(
        'Seller 1: Hello',
        results[i].transcript,
        'Stop words are not part of the call: ' + messages[i]
      );
    }
  }

  @IsTest
  static void shouldContinue_WhenStopIsPartOfTheConversation() {
    List<String> messages = new List<String>{
      'When would you stop using your spreadsheets?',
      'We help you stop the practice of paying late overtime',
      'By the end of the quarter you can decide',
      'It was a non-stop week, I imagine'
    };
    List<SC_LogTurn.Request> requests = new List<SC_LogTurn.Request>();
    for (String message : messages) {
      requests.add(buildTurn('', 0, message));
    }
    Test.startTest();
    List<SC_LogTurn.Result> results = SC_LogTurn.execute(requests);
    Test.stopTest();
    for (Integer i = 0; i < messages.size(); i++) {
      Assert.isFalse(results[i].isCallOver, 'Goes on: ' + messages[i]);
    }
  }

  @IsTest
  static void shouldKeepWordsBeforeStop_WhenInTheSameMessage() {
    Test.startTest();
    SC_LogTurn.Result result = logTurn(
      '',
      0,
      'Shall we meet on Tuesday? End practice.'
    );
    Test.stopTest();
    Assert.areEqual(
      'Seller 1: Shall we meet on Tuesday?',
      result.transcript,
      'The last words still count'
    );
    Assert.isTrue(result.isCallOver, 'The call ends');
  }

  @IsTest
  static void shouldEndCall_WhenMaximumIsReached() {
    Test.startTest();
    SC_LogTurn.Result result = logTurn(
      '',
      SC_LogTurn.MAX_TURNS - 1,
      'x'.repeat(SC_LogTurn.MAX_LINE + 50)
    );
    Test.stopTest();
    Assert.isTrue(result.isCallOver, 'The call ends by itself');
    Assert.areEqual(
      'Seller 25: ' + 'x'.repeat(SC_LogTurn.MAX_LINE),
      result.transcript,
      'A long message is cut, so the log stays bounded'
    );
  }

  @IsTest
  static void shouldCountNothing_WhenMessageHasNoWords() {
    Test.startTest();
    SC_LogTurn.Result result = logTurn(null, 0, null);
    Test.stopTest();
    Assert.areEqual('0', result.turnCount, 'Nothing was said');
    Assert.areEqual('', result.transcript, 'Nothing is logged');
  }

  @IsTest
  static void shouldStartSimulation_WhenScenarioExists() {
    SC_TestData.useContent();
    Test.startTest();
    SC_StartPractice.Result result = start(' first CALL ');
    Test.stopTest();
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    Assert.areEqual(SC_TestData.SCENARIO, result.checkedKey, 'Scenario key');
    Assert.areEqual('Too expensive.\nNo time.', result.objections, 'Cleaned');
    Assert.areEqual(SC_TestData.LONG_TEXT, result.buyerProfile, 'Not cut');
    Assert.isTrue(
      result.introduction.startsWith('This is a practice call, a simulation.'),
      'It says so at the start: ' + result.introduction
    );
    Assert.isTrue(
      result.introduction.contains(SC_Playbook.SAMPLE_NOTICE),
      'Sample content is marked'
    );
    Assert.isTrue(
      result.introduction.endsWith('Dana Sample (simulated buyer): Hello?'),
      'The buyer opens the call'
    );
  }

  @IsTest
  static void shouldRefuseToStart_WhenScenarioIsUnknown() {
    SC_TestData.useContent();
    Test.startTest();
    SC_StartPractice.Result unknown = start('A real customer');
    SC_StartPractice.Result blank = start(null);
    Test.stopTest();
    Assert.isFalse(unknown.isSuccess, 'Unknown scenario');
    Assert.areEqual(SC_Playbook.NO_SCENARIO, unknown.errorMessage, 'Reason');
    Assert.areEqual(SC_Playbook.NO_SCENARIO, blank.errorMessage, 'No key');
  }

  @IsTest
  static void shouldStartEachCall_WhenManyRequests() {
    SC_TestData.useContent();
    List<SC_StartPractice.Request> requests = new List<SC_StartPractice.Request>();
    for (Integer i = 0; i < 251; i++) {
      SC_StartPractice.Request request = new SC_StartPractice.Request();
      request.scenarioKey = SC_TestData.SCENARIO;
      requests.add(request);
    }
    Test.startTest();
    Set<String> practiceIds = new Set<String>();
    for (SC_StartPractice.Result result : SC_StartPractice.execute(requests)) {
      practiceIds.add(result.practiceId);
    }
    Test.stopTest();
    Assert.areEqual(251, practiceIds.size(), 'Each call has its own Id');
  }

  @IsTest
  static void shouldSuggestFirstScenario_WhenNothingIsSaved() {
    SC_TestData.useContent();
    SC_ListScenarios.Result result = listAsSeller(
      '20',
      new List<SC_Practice_Session__c>()
    );
    Assert.areEqual(
      '1. First call [key: First]: A short call. (fictional sample) No saved session.\n' +
      '2. Second call [key: Second]: A short call. No saved session.',
      result.scenarioList,
      'Path order'
    );
    Assert.isTrue(
      result.suggestion.startsWith('First call [key: First], because'),
      result.suggestion
    );
  }

  @IsTest
  static void shouldSuggestNextInPath_WhenFirstIsSaved() {
    SC_TestData.useContent();
    SC_ListScenarios.Result result = listAsSeller(
      '1',
      new List<SC_Practice_Session__c>{
        SC_TestData.buildSession(
          SC_TestData.SCENARIO,
          Date.newInstance(2026, 3, 5),
          'Not shown',
          'Not shown'
        )
      }
    );
    Assert.isTrue(
      result.suggestion.startsWith('Second call [key: Second], because'),
      result.suggestion
    );
    Assert.isTrue(
      result.scenarioList.endsWith('Last saved session: 5 Mar 2026.'),
      'Limited to one, with its date: ' + result.scenarioList
    );
  }

  @IsTest
  static void shouldSuggestWeakest_WhenAllAreSaved() {
    SC_TestData.useContent();
    Date day = Date.newInstance(2026, 3, 5);
    SC_ListScenarios.Result result = listAsSeller(
      'x',
      new List<SC_Practice_Session__c>{
        SC_TestData.buildSession('First', day, 'Partly shown', 'Shown'),
        SC_TestData.buildSession('Second', day, 'Not shown', 'Shown'),
        // An older, weaker session does not count.
        SC_TestData.buildSession(
          'First',
          day.addDays(-1),
          'Not shown',
          'Not shown'
        )
      }
    );
    Assert.isTrue(
      result.suggestion.startsWith('Second call [key: Second], because'),
      result.suggestion
    );
  }

  @IsTest
  static void shouldSuggestRestart_WhenEverythingIsShown() {
    SC_TestData.useContent();
    Date day = Date.newInstance(2026, 3, 5);
    SC_ListScenarios.Result result = listAsSeller(
      '20',
      new List<SC_Practice_Session__c>{
        SC_TestData.buildSession('First', day, 'Shown', 'Shown'),
        SC_TestData.buildSession('Second', day, 'Shown', 'Shown')
      }
    );
    Assert.isTrue(
      result.suggestion.startsWith('First call [key: First], to start'),
      result.suggestion
    );
  }

  @IsTest
  static void shouldExplain_WhenNoScenariosAreSetUp() {
    SC_Playbook.scenarios = new List<SC_Scenario__mdt>();
    SC_ListScenarios.Result result = listAsSeller(
      '20',
      new List<SC_Practice_Session__c>()
    );
    Assert.isFalse(result.isSuccess, 'Nothing to list');
    Assert.isTrue(
      result.errorMessage.startsWith('No practice scenarios are set up'),
      result.errorMessage
    );
  }

  @IsTest
  static void shouldReturnWholePlaybook_WhenAsked() {
    SC_TestData.useContent();
    Test.startTest();
    SC_GetPlaybook.Result result = getPlaybook('all');
    Test.stopTest();
    Assert.isTrue(
      result.criteria.contains(SC_TestData.LONG_TEXT),
      'Long text is not cut'
    );
    Assert.isTrue(
      result.criteria.endsWith(SC_Playbook.SAMPLE_NOTICE),
      'Samples are marked'
    );
    Assert.areEqual(
      '- Trial: The trial lasts 30 days.',
      result.productFacts,
      'Own content has no sample note'
    );
  }

  @IsTest
  static void shouldReturnFactsOnly_WhenAsked() {
    SC_TestData.useContent();
    SC_Playbook.facts = new List<SC_Product_Fact__mdt>();
    Test.startTest();
    SC_GetPlaybook.Result result = getPlaybook('facts');
    Test.stopTest();
    Assert.areEqual('', result.criteria, 'No criteria');
    Assert.areEqual(
      'No approved product facts are set up.',
      result.productFacts,
      'It says so when there are none'
    );
  }

  @IsTest
  static void shouldExplain_WhenNoCriteriaAreSetUp() {
    SC_Playbook.criteria = new List<SC_Criterion__mdt>();
    Test.startTest();
    SC_GetPlaybook.Result result = getPlaybook('all');
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'No feedback without criteria');
    Assert.areEqual(SC_Playbook.NO_CRITERIA, result.errorMessage, 'Reason');
  }

  @IsTest
  static void shouldReadContent_WhenSellerHasPermissionSet() {
    User seller = SC_TestData.createSeller('reader', true);
    System.runAs(seller) {
      Test.startTest();
      List<SC_Scenario__mdt> scenarios = SC_Playbook.getScenarios();
      SC_Playbook.getFacts();
      SC_Playbook.criteria = null;
      String errorMessage = '';
      try {
        SC_Playbook.getCriteria();
      } catch (SC_Playbook.PracticeException e) {
        errorMessage = e.getMessage();
      }
      Test.stopTest();
      Assert.isNotNull(scenarios, 'Scenarios can be read');
      Assert.areNotEqual(
        SC_Playbook.NO_ACCESS,
        errorMessage,
        'Criteria can be read'
      );
    }
  }

  @IsTest
  static void shouldFollowDisplayOrder_WhenReadingTheOrg() {
    User seller = SC_TestData.createSeller('sorter', true);
    List<Decimal> positions = new List<Decimal>();
    System.runAs(seller) {
      Test.startTest();
      // Facts may be empty in an org, but never fail.
      for (SC_Product_Fact__mdt fact : SC_Playbook.getFacts()) {
        positions.add(fact.Display_Order__c ?? 9999);
      }
      Test.stopTest();
    }
    List<Decimal> sorted = positions.clone();
    sorted.sort();
    Assert.areEqual(sorted, positions, 'Sorted by position, not by name');
  }

  @IsTest
  static void shouldExplainPlainly_WhenUserHasNoAccess() {
    User seller = SC_TestData.createSeller('outsider', false);
    System.runAs(seller) {
      Test.startTest();
      SC_ListScenarios.Result listed = listScenarios('20');
      SC_StartPractice.Result started = start(SC_TestData.SCENARIO);
      SC_GetPlaybook.Result playbook = getPlaybook('all');
      SC_GetPlaybook.Result facts = getPlaybook('facts');
      Test.stopTest();
      Assert.areEqual(SC_Playbook.NO_ACCESS, listed.errorMessage, 'List');
      Assert.areEqual(SC_Playbook.NO_ACCESS, started.errorMessage, 'Start');
      Assert.areEqual(SC_Playbook.NO_ACCESS, playbook.errorMessage, 'Criteria');
      Assert.areEqual(SC_Playbook.NO_ACCESS, facts.errorMessage, 'Facts');
    }
  }
}
