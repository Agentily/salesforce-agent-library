/** Tests writing and saving drafts. */
@IsTest
private class CH_DraftTest {
  private static final String DECISION = 'We will refund 20.00 to your account.';

  @TestSetup
  static void createRunner() {
    CH_TestData.createRunner();
  }

  private static List<CH_PrepareDraft.Result> runPrepare(
    List<CH_PrepareDraft.Request> requests
  ) {
    List<CH_PrepareDraft.Result> results;
    System.runAs(CH_TestData.getRunner()) {
      results = CH_PrepareDraft.execute(requests);
    }
    return results;
  }

  private static CH_PrepareDraft.Result prepare(
    String reference,
    String kind,
    String decision,
    String isApproved
  ) {
    return runPrepare(
      new List<CH_PrepareDraft.Request>{
        CH_TestData.askDraft(reference, kind, decision, isApproved)
      }
    )[0];
  }

  private static List<CH_SaveDraft.Result> runSave(
    List<CH_SaveDraft.Request> requests
  ) {
    List<CH_SaveDraft.Result> results;
    System.runAs(CH_TestData.getRunner()) {
      results = CH_SaveDraft.execute(requests);
    }
    return results;
  }

  private static CH_SaveDraft.Result save(CH_PrepareDraft.Result shown) {
    return runSave(
      new List<CH_SaveDraft.Request>{ CH_TestData.askSaveDraft(shown) }
    )[0];
  }

  private static CH_Complaint__c createComplaint() {
    return CH_TestData.createComplaint(CH_TestData.createCustomer(), 1, 9);
  }

  @IsTest
  static void shouldUseOnlyFacts_WhenAcknowledgementIsWritten() {
    CH_Complaint__c record = createComplaint();
    CH_PrepareDraft.Result result = prepare(
      record.Name,
      'Acknowledgement',
      null,
      null
    );
    Assert.areEqual(
      'DRAFT, NOT SENT. NEEDS HUMAN REVIEW before anyone uses it.\n\nDear ' +
        CH_TestData.PERSON_NAME +
        ',\n\nThank you for contacting us. This is to confirm that we received your complaint on ' +
        CH_TextRules.formatDay(Date.today().addDays(-40)) +
        '. Your reference is ' +
        record.Name +
        '.\n\nWhat we recorded from you:\n' +
        CH_TestData.HAPPENED +
        '\n\nWhat you asked for:\n' +
        CH_TestData.OUTCOME +
        '\n\nIf anything above is not right, please tell us.\n\n[Reviewer: say when the customer can expect a reply, using your company\'s own rules.]\n\nKind regards,\n[Reviewer: your name and contact details]',
      result.draft,
      'Error: ' + result.errorMessage
    );
  }

  @IsTest
  static void shouldLeaveGap_WhenResponseHasNoDecision() {
    CH_PrepareDraft.Result result = prepare(
      createComplaint().Id,
      'response',
      null,
      null
    );
    Assert.isTrue(
      result.draft.contains(
        '[Reviewer: add what you found and the approved decision.'
      ),
      'A gap, not an invented decision: ' + result.draft
    );
    Assert.isFalse(result.draft.contains('Our decision'), 'No decision');
  }

  @IsTest
  static void shouldIncludeDecision_WhenUserSaysItIsApproved() {
    CH_PrepareDraft.Result result = prepare(
      createComplaint().Id,
      'response',
      DECISION,
      'yes'
    );
    Assert.isTrue(
      result.draft.contains('Our decision:\n' + DECISION),
      'Word for word: ' + result.draft
    );
    Assert.areEqual('yes', result.checkedApproval, 'Kept for the save');
  }

  @IsTest
  static void shouldRefuse_WhenDecisionMayNotBeUsed() {
    CH_Complaint__c record = createComplaint();
    Assert.isTrue(
      prepare(record.Id, 'response', DECISION, '')
        .errorMessage.contains('Has it been approved'),
      'Not said to be approved'
    );
    Assert.isTrue(
      prepare(record.Id, 'poem', null, null)
        .errorMessage.contains('Which draft do you need'),
      'Unknown kind'
    );
  }

  @IsTest
  static void shouldLeaveOutDecision_WhenDraftIsAcknowledgement() {
    CH_PrepareDraft.Result result = prepare(
      createComplaint().Id,
      'acknowledgement',
      DECISION,
      'yes'
    );
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    Assert.isFalse(result.draft.contains('refund'), 'Draft: ' + result.draft);
    Assert.areEqual('', result.checkedDecision, 'Not kept for the save');
  }

  @IsTest
  static void shouldRefuse_WhenLetterIsAlreadySent() {
    CH_Complaint__c record = createComplaint();
    record.Acknowledgement_Sent_Date__c = Date.today();
    update record;
    Assert.isTrue(
      prepare(record.Id, 'acknowledgement', null, null)
        .errorMessage.contains('acknowledgement recorded as sent'),
      'Acknowledged'
    );
    record.Final_Response_Sent_Date__c = Date.today();
    update record;
    Assert.isTrue(
      prepare(record.Id, 'response', null, null)
        .errorMessage.contains('final response recorded as sent'),
      'Answered'
    );
  }

  @IsTest
  static void shouldSaveExactDraftOnce_WhenUserAgreed() {
    CH_Complaint__c record = createComplaint();
    CH_PrepareDraft.Result shown = prepare(
      record.Id,
      'response',
      DECISION,
      'yes'
    );
    CH_SaveDraft.Result result = save(shown);
    Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    Assert.isTrue(result.message.contains('Nothing was sent.'), 'Honest');
    CH_Complaint_Entry__c entry = [
      SELECT Complaint__c, Type__c, Details__c
      FROM CH_Complaint_Entry__c
    ];
    Assert.areEqual(record.Id, entry.Complaint__c, 'The complaint');
    Assert.areEqual('Draft Response', entry.Type__c, 'The type');
    Assert.areEqual(
      shown.draft,
      CH_TextRules.cleanText(entry.Details__c),
      'The exact draft'
    );
    CH_SaveDraft.Result second = save(shown);
    Assert.isTrue(
      second.errorMessage.contains('The same draft is already saved'),
      'Second save: ' + second.errorMessage
    );
  }

  @IsTest
  static void shouldSaveNothing_WhenComplaintChanged() {
    CH_Complaint__c record = createComplaint();
    CH_PrepareDraft.Result shown = prepare(
      record.Id,
      'acknowledgement',
      null,
      null
    );
    record.Desired_Outcome__c = 'A refund.';
    update record;
    Assert.isTrue(
      save(shown).errorMessage.contains('changed since you saw the draft'),
      'The facts are different now'
    );
    Assert.isFalse(
      save(new CH_PrepareDraft.Result()).isSuccess,
      'Empty request'
    );
    Assert.areEqual(0, [SELECT COUNT() FROM CH_Complaint_Entry__c], 'Nothing');
  }

  @IsTest
  static void shouldSaveAll_WhenManyAreSent() {
    List<CH_PrepareDraft.Request> requests = new List<CH_PrepareDraft.Request>();
    for (
      CH_Complaint__c record : CH_TestData.createComplaints(
        CH_TestData.createManyPeople()
      )
    ) {
      requests.add(
        CH_TestData.askDraft(record.Id, 'acknowledgement', null, null)
      );
    }
    List<CH_SaveDraft.Request> saves = new List<CH_SaveDraft.Request>();
    for (CH_PrepareDraft.Result shown : runPrepare(requests)) {
      saves.add(CH_TestData.askSaveDraft(shown));
    }
    Test.startTest();
    List<CH_SaveDraft.Result> results = runSave(saves);
    Test.stopTest();
    Assert.areEqual(
      CH_TestData.BULK_SIZE,
      [SELECT COUNT() FROM CH_Complaint_Entry__c],
      'First error: ' + results[0].errorMessage
    );
  }
}
