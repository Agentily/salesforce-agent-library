/** Tests saving sessions, who can see them, and the seller's own progress. */
@IsTest
private class SC_SessionTest {
  /** Saves as this seller, whatever the access of the user who runs the test. */
  private static SC_SaveSession.Result saveAs(
    User seller,
    SC_PracticeRecord practice
  ) {
    SC_SaveSession.Result result;
    System.runAs(seller) {
      result = save(practice);
    }
    return result;
  }

  private static SC_PrepareSave.Result prepare(SC_PracticeRecord practice) {
    return SC_PrepareSave.execute(new List<SC_PracticeRecord>{ practice })[0];
  }

  private static SC_SaveSession.Result save(SC_PracticeRecord practice) {
    return SC_SaveSession.execute(new List<SC_PracticeRecord>{ practice })[0];
  }

  private static SC_MyProgress.Result getProgress(String maximum) {
    SC_MyProgress.Request request = new SC_MyProgress.Request();
    request.maxSessions = maximum;
    return SC_MyProgress.execute(new List<SC_MyProgress.Request>{ request })[0];
  }

  private static Integer countSessions() {
    return [SELECT COUNT() FROM SC_Practice_Session__c];
  }

  @IsTest
  static void shouldSayWhatAndWhoCanSee_WhenPreparing() {
    SC_TestData.useContent();
    Test.startTest();
    SC_PrepareSave.Result result = prepare(SC_TestData.buildPractice());
    Test.stopTest();
    Assert.areEqual(
      'Scenario: First call\nDate: ' +
        SC_OwnSessions.formatDay(Date.today()) +
        '\nLevels: Opening: Shown; Next step: Partly shown; Questions: Not shown\n' +
        'Written feedback: AI practice feedback, not a performance review. Went well: You opened clearly. Try next time: Propose a date.\n' +
        'Not saved with it: the call itself and the quotes.\n' +
        SC_SessionBuilder.WHO_CAN_SEE,
      result.proposal,
      'Everything the seller agrees to'
    );
    Assert.areEqual(0, countSessions(), 'Nothing is saved');
  }

  @IsTest
  static void shouldSaveForSeller_WhenConfirmed() {
    SC_TestData.useContent();
    User seller = SC_TestData.createSeller('seller', true);
    SC_PracticeRecord practice = SC_TestData.buildConfirmedPractice();
    Test.startTest();
    SC_SaveSession.Result result = saveAs(seller, practice);
    Test.stopTest();
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    SC_Practice_Session__c session = [
      SELECT
        OwnerId,
        Scenario_Key__c,
        Practised_On__c,
        Shown_Count__c,
        Partly_Shown_Count__c,
        Not_Shown_Count__c,
        Levels__c,
        Feedback__c
      FROM SC_Practice_Session__c
    ];
    Assert.areEqual(seller.Id, session.OwnerId, 'Owned by the seller');
    Assert.areEqual(SC_TestData.SCENARIO, session.Scenario_Key__c, 'Scenario');
    Assert.areEqual(Date.today(), session.Practised_On__c, 'Date');
    Assert.areEqual(1, session.Shown_Count__c, 'Shown');
    Assert.areEqual(1, session.Partly_Shown_Count__c, 'Partly shown');
    Assert.areEqual(1, session.Not_Shown_Count__c, 'Not shown');
    Assert.areEqual(
      'Opening | Opening | Shown\nNext_Step | Next step | Partly shown\nQuestions | Questions | Not shown',
      session.Levels__c,
      'Levels'
    );
    Assert.isFalse(
      session.Feedback__c.contains(SC_TestData.OPENING_QUOTE),
      'Quotes are not saved'
    );
  }

  @IsTest
  static void shouldLeaveOutFeedback_WhenSellerWantsLevelsOnly() {
    SC_TestData.useContent();
    User seller = SC_TestData.createSeller('seller', true);
    SC_PracticeRecord practice = SC_TestData.buildPractice();
    practice.saveScope = 'levels';
    practice.confirmedProposal = prepare(practice).proposal;
    Test.startTest();
    SC_SaveSession.Result result = saveAs(seller, practice);
    Test.stopTest();
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    Assert.isTrue(
      practice.confirmedProposal.contains('Written feedback: not included'),
      'The seller is told'
    );
    Assert.isNull(
      [SELECT Feedback__c FROM SC_Practice_Session__c].Feedback__c,
      'No written feedback'
    );
  }

  @IsTest
  static void shouldRefuse_WhenSavedBefore() {
    SC_TestData.useContent();
    User seller = SC_TestData.createSeller('seller', true);
    SC_PracticeRecord practice = SC_TestData.buildConfirmedPractice();
    saveAs(seller, practice);
    Test.startTest();
    SC_SaveSession.Result result = saveAs(seller, practice);
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'Saved only once');
    Assert.isTrue(
      result.errorMessage.endsWith('It is already saved.'),
      result.errorMessage
    );
    Assert.areEqual(1, countSessions(), 'One record');
  }

  @IsTest
  static void shouldRefuse_WhenKeyBelongsToAnotherSeller() {
    SC_TestData.useContent();
    SC_PracticeRecord practice = SC_TestData.buildConfirmedPractice();
    saveAs(SC_TestData.createSeller('first', true), practice);
    User copycat = SC_TestData.createSeller('copycat', true);
    Test.startTest();
    SC_SaveSession.Result result = saveAs(copycat, practice);
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'The key is unique');
    Assert.areEqual(1, countSessions(), 'One record');
  }

  @IsTest
  static void shouldRefuse_WhenTextDiffersFromWhatWasAgreed() {
    SC_TestData.useContent();
    User seller = SC_TestData.createSeller('seller', true);
    SC_PracticeRecord practice = SC_TestData.buildConfirmedPractice();
    practice.saveScope = 'levels';
    Test.startTest();
    SC_SaveSession.Result result = saveAs(seller, practice);
    Test.stopTest();
    Assert.isTrue(
      result.errorMessage.contains('changed since you agreed'),
      result.errorMessage
    );
    Assert.areEqual(0, countSessions(), 'Nothing saved');
  }

  @IsTest
  static void shouldRefuse_WhenScopeIsUnknown() {
    SC_TestData.useContent();
    SC_PracticeRecord practice = SC_TestData.buildPractice();
    practice.saveScope = 'everything';
    Test.startTest();
    SC_PrepareSave.Result result = prepare(practice);
    Test.stopTest();
    Assert.isTrue(
      result.errorMessage.startsWith('Choose to save'),
      result.errorMessage
    );
  }

  @IsTest
  static void shouldRefuse_WhenPracticeIdIsInvalid() {
    SC_TestData.useContent();
    SC_PracticeRecord practice = SC_TestData.buildPractice();
    practice.practiceId = '';
    Test.startTest();
    SC_PrepareSave.Result result = prepare(practice);
    Test.stopTest();
    Assert.areEqual(
      'There is no finished practice call to save.',
      result.errorMessage,
      'Reason'
    );
  }

  @IsTest
  static void shouldSaveEachOnce_WhenManyRequests() {
    SC_TestData.useContent();
    User seller = SC_TestData.createSeller('seller', true);
    List<SC_PracticeRecord> practices = new List<SC_PracticeRecord>();
    for (Integer i = 0; i < 250; i++) {
      practices.add(SC_TestData.buildConfirmedPractice());
    }
    practices.add(practices[0]);
    Test.startTest();
    List<SC_SaveSession.Result> results;
    System.runAs(seller) {
      results = SC_SaveSession.execute(practices);
    }
    Test.stopTest();
    Assert.areEqual(250, countSessions(), 'The repeated call is saved once');
    Assert.isFalse(results[250].isSuccess, 'The repeat is refused');
  }

  @IsTest
  static void shouldSaveNothing_WhenUserHasNoAccess() {
    SC_TestData.useContent();
    SC_PracticeRecord practice = SC_TestData.buildConfirmedPractice();
    User outsider = SC_TestData.createSeller('outsider', false);
    SC_SaveSession.Result saved;
    SC_MyProgress.Result progress;
    Test.startTest();
    System.runAs(outsider) {
      saved = save(practice);
      progress = getProgress('10');
    }
    Test.stopTest();
    Assert.isTrue(
      saved.errorMessage.endsWith(SC_Playbook.NO_ACCESS),
      saved.errorMessage
    );
    Assert.areEqual(SC_Playbook.NO_ACCESS, progress.errorMessage, 'Progress');
    Assert.areEqual(0, countSessions(), 'Nothing saved');
  }

  @IsTest
  static void shouldCountByCriterion_WhenSellerHasSessions() {
    Date day = Date.newInstance(2026, 3, 5);
    SC_Practice_Session__c latest = SC_TestData.buildSession(
      'Second',
      day,
      'Shown',
      'Not shown'
    );
    latest.Feedback__c = 'Went well:\nthe opening.';
    // A line changed by hand is left out.
    latest.Levels__c += '\nbroken line';
    SC_MyProgress.Result result;
    System.runAs(SC_TestData.createSeller('seller', true)) {
      insert new List<SC_Practice_Session__c>{
        SC_TestData.buildSession(
          'First',
          day.addDays(-1),
          'Not shown',
          'Shown'
        ),
        latest
      };
      Test.startTest();
      result = getProgress('1');
      Test.stopTest();
    }
    Assert.areEqual(
      '- 5 Mar 2026, Second call: shown 1, partly shown 0, not shown 1. Went well: the opening.',
      result.sessions,
      'The newest session'
    );
    Assert.areEqual(
      'Based on your latest 2 saved sessions.\n' +
        '- Opening: shown in 1 of 2. Latest: shown. First: not shown.\n' +
        '- Questions: shown in 1 of 2. Latest: not shown. First: shown.',
      result.progress,
      'Progress over all sessions'
    );
  }

  @IsTest
  static void shouldShowOnlyOwnSessions_WhenOthersAreShared() {
    User owner = SC_TestData.createSeller('owner', true);
    User reader = SC_TestData.createSeller('reader', true);
    SC_Practice_Session__c session = SC_TestData.buildSession(
      'First',
      Date.newInstance(2026, 3, 5),
      'Shown',
      'Shown'
    );
    System.runAs(owner) {
      insert session;
      insert new SC_Practice_Session__Share(
        ParentId = session.Id,
        UserOrGroupId = reader.Id,
        AccessLevel = 'Read'
      );
    }
    System.runAs(reader) {
      Test.startTest();
      SC_MyProgress.Result result = getProgress('abc');
      Test.stopTest();
      Assert.areEqual(1, countSessions(), 'The record is shared');
      Assert.areEqual(
        'You have no saved practice sessions yet.',
        result.errorMessage,
        'Still not shown, because it belongs to someone else'
      );
    }
  }

  @IsTest
  static void shouldHideRecords_WhenTheyBelongToAnotherSeller() {
    User owner = SC_TestData.createSeller('owner', true);
    User colleague = SC_TestData.createSeller('other', true);
    System.runAs(owner) {
      insert SC_TestData.buildSession(
        'First',
        Date.newInstance(2026, 3, 5),
        'Shown',
        'Shown'
      );
    }
    Test.startTest();
    System.runAs(colleague) {
      Assert.areEqual(
        0,
        [SELECT COUNT() FROM SC_Practice_Session__c WITH USER_MODE],
        'Sessions are private'
      );
    }
    Test.stopTest();
  }
}
