/** Tests status changes, notes, review flags and closing. */
@IsTest
private class CH_UpdateTest {
  @TestSetup
  static void createRunner() {
    CH_TestData.createRunner();
  }

  private static List<CH_CheckUpdate.Result> runCheck(
    List<CH_CheckUpdate.Request> requests
  ) {
    List<CH_CheckUpdate.Result> results;
    System.runAs(CH_TestData.getRunner()) {
      results = CH_CheckUpdate.execute(requests);
    }
    return results;
  }

  private static CH_CheckUpdate.Result check(
    String reference,
    String status,
    String note,
    String flag
  ) {
    return runCheck(
      new List<CH_CheckUpdate.Request>{
        CH_TestData.askUpdate(reference, status, note, flag)
      }
    )[0];
  }

  private static List<CH_SaveUpdate.Result> runSave(
    List<CH_SaveUpdate.Request> requests
  ) {
    List<CH_SaveUpdate.Result> results;
    System.runAs(CH_TestData.getRunner()) {
      results = CH_SaveUpdate.execute(requests);
    }
    return results;
  }

  private static CH_SaveUpdate.Result save(CH_CheckUpdate.Result checked) {
    return runSave(
      new List<CH_SaveUpdate.Request>{ CH_TestData.askSaveUpdate(checked) }
    )[0];
  }

  private static CH_Complaint__c reload(Id recordId) {
    return [
      SELECT Id, Name, Status__c, Needs_Person_Review__c, Decision__c
      FROM CH_Complaint__c
      WHERE Id = :recordId
    ];
  }

  @IsTest
  static void shouldSaveStatusAndNote_WhenUserAgreed() {
    CH_Complaint__c record = CH_TestData.createComplaint(
      CH_TestData.createCustomer(),
      1,
      9
    );
    CH_CheckUpdate.Result checked = check(
      record.Name,
      'in progress',
      'Called the carrier.',
      null
    );
    Assert.isTrue(
      checked.summary.endsWith(
        'Status: from New to In Progress\nNote to add: Called the carrier.'
      ),
      'Shown: ' + checked.summary
    );
    Assert.areEqual('New', reload(record.Id).Status__c, 'Not saved yet');
    CH_SaveUpdate.Result result = save(checked);
    Assert.areEqual(
      'Saved on ' +
        record.Name +
        '. The status is now In Progress. The note was added. Nothing was sent to the customer.',
      result.message,
      'Error: ' + result.errorMessage
    );
    Assert.areEqual('In Progress', reload(record.Id).Status__c, 'Status');
    CH_Complaint_Entry__c note = [
      SELECT Type__c, Details__c
      FROM CH_Complaint_Entry__c
    ];
    Assert.areEqual('Note', note.Type__c, 'Type');
    Assert.areEqual('Called the carrier.', note.Details__c, 'Note');
  }

  @IsTest
  static void shouldFlagWithoutReason_WhenPersonIsNeeded() {
    CH_Complaint__c record = CH_TestData.createComplaint(
      CH_TestData.createCustomer(),
      1,
      9
    );
    CH_CheckUpdate.Result checked = check(record.Id, null, null, 'yes');
    Assert.isTrue(
      checked.summary.endsWith('No reason is saved, and no alert is sent.'),
      'Shown: ' + checked.summary
    );
    Assert.isTrue(
      save(checked).message.contains('please tell your team lead yourself'),
      'Says that no alert is sent'
    );
    Assert.isTrue(reload(record.Id).Needs_Person_Review__c, 'The flag');
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM CH_Complaint_Entry__c],
      'No reason'
    );
    Assert.isTrue(
      check(record.Id, null, null, 'yes')
        .errorMessage.contains('already flagged'),
      'Only once'
    );
  }

  @IsTest
  static void shouldNotClose_WhenNoFinalResponseIsRecorded() {
    CH_Complaint__c record = CH_TestData.createComplaint(
      CH_TestData.createCustomer(),
      1,
      9
    );
    CH_CheckUpdate.Result checked = check(record.Id, 'Closed', null, null);
    Assert.isFalse(checked.isSuccess, 'Refused');
    Assert.isTrue(
      checked.errorMessage.contains('no final response is recorded as sent'),
      'Reason: ' + checked.errorMessage
    );
  }

  @IsTest
  static void shouldClose_WhenPersonRecordedFinalResponse() {
    CH_Complaint__c record = CH_TestData.createComplaint(
      CH_TestData.createCustomer(),
      1,
      9
    );
    record.Final_Response_Sent_Date__c = Date.today();
    update record;
    CH_CheckUpdate.Result checked = check(record.Id, 'Closed', null, null);
    Assert.isTrue(
      checked.summary.endsWith('Decision, recorded by a person: not recorded'),
      'Shown: ' + checked.summary
    );
    Assert.isTrue(save(checked).isSuccess, 'Closed');
    Assert.areEqual('Closed', reload(record.Id).Status__c, 'Status');
    Assert.isNull(reload(record.Id).Decision__c, 'The agent decides nothing');
    Assert.isTrue(
      check(record.Id, 'In Progress', null, null)
        .errorMessage.contains('Only a person can reopen it'),
      'Not reopened by the agent'
    );
  }

  @IsTest
  static void shouldSaveNothing_WhenFinalResponseDateIsRemovedLater() {
    CH_Complaint__c record = CH_TestData.createComplaint(
      CH_TestData.createCustomer(),
      1,
      9
    );
    record.Final_Response_Sent_Date__c = Date.today();
    update record;
    CH_CheckUpdate.Result checked = check(record.Id, 'Closed', null, null);
    record.Final_Response_Sent_Date__c = null;
    update record;
    Assert.isFalse(save(checked).isSuccess, 'Checked again at the save');
    Assert.areEqual('New', reload(record.Id).Status__c, 'Still open');
  }

  @IsTest
  static void shouldRefuse_WhenChangeIsNotPossible() {
    CH_Complaint__c record = CH_TestData.createComplaint(
      CH_TestData.createCustomer(),
      1,
      9
    );
    Map<String, CH_CheckUpdate.Request> expected = new Map<String, CH_CheckUpdate.Request>{
      'What should change?' => CH_TestData.askUpdate(record.Id, '', '', ''),
      'That is not a status' => CH_TestData.askUpdate(
        record.Id,
        'Upheld',
        null,
        null
      ),
      'already has the status New' => CH_TestData.askUpdate(
        record.Id,
        'New',
        null,
        null
      ),
      'guess about someone' => CH_TestData.askUpdate(
        record.Id,
        null,
        'He seems to have dementia.',
        null
      ),
      'That text is a draft' => CH_TestData.askUpdate(
        record.Id,
        null,
        CH_DraftWriter.LABEL + ' Dear customer,',
        null
      ),
      'No complaint with that number' => CH_TestData.askUpdate(
        'CMP-99999999',
        'In Progress',
        null,
        null
      )
    };
    for (String reason : expected.keySet()) {
      CH_CheckUpdate.Result result = runCheck(
        new List<CH_CheckUpdate.Request>{ expected.get(reason) }
      )[0];
      Assert.isFalse(result.isSuccess, 'Refused: ' + reason);
      Assert.isTrue(
        result.errorMessage.contains(reason),
        reason + ' in: ' + result.errorMessage
      );
    }
  }

  @IsTest
  static void shouldAddNoteOnce_WhenSaveRunsTwice() {
    CH_Complaint__c record = CH_TestData.createComplaint(
      CH_TestData.createCustomer(),
      1,
      9
    );
    CH_CheckUpdate.Result checked = check(
      record.Id,
      null,
      'Line one\r\nLine two',
      null
    );
    Assert.isTrue(save(checked).isSuccess, 'First save');
    CH_SaveUpdate.Result second = save(checked);
    Assert.isTrue(
      second.errorMessage.contains('same note was already added'),
      'Second save: ' + second.errorMessage
    );
    Assert.areEqual(1, [SELECT COUNT() FROM CH_Complaint_Entry__c], 'One note');
  }

  @IsTest
  static void shouldSaveNothing_WhenTextIsNotWhatUserSaw() {
    CH_Complaint__c record = CH_TestData.createComplaint(
      CH_TestData.createCustomer(),
      1,
      9
    );
    CH_CheckUpdate.Result checked = check(record.Id, null, 'A note', null);
    checked.checkedNote = 'Another note';
    Assert.isTrue(
      save(checked).errorMessage.contains('changed since you agreed'),
      'Different note'
    );
    Assert.areEqual(0, [SELECT COUNT() FROM CH_Complaint_Entry__c], 'Nothing');
  }

  @IsTest
  static void shouldSaveAll_WhenManyAreSent() {
    List<CH_CheckUpdate.Request> checks = new List<CH_CheckUpdate.Request>();
    for (
      CH_Complaint__c record : CH_TestData.createComplaints(
        CH_TestData.createManyPeople()
      )
    ) {
      checks.add(
        CH_TestData.askUpdate(record.Id, 'In Progress', 'A note', 'yes')
      );
    }
    List<CH_SaveUpdate.Request> saves = new List<CH_SaveUpdate.Request>();
    for (CH_CheckUpdate.Result checked : runCheck(checks)) {
      saves.add(CH_TestData.askSaveUpdate(checked));
    }
    saves.add(saves[0]);
    Test.startTest();
    List<CH_SaveUpdate.Result> results = runSave(saves);
    Test.stopTest();
    Assert.areEqual(
      CH_TestData.BULK_SIZE,
      [SELECT COUNT() FROM CH_Complaint__c WHERE Status__c = 'In Progress'],
      'First error: ' + results[0].errorMessage
    );
    Assert.areEqual(
      CH_TestData.BULK_SIZE,
      [SELECT COUNT() FROM CH_Complaint_Entry__c],
      'One note each'
    );
    Assert.isFalse(results[CH_TestData.BULK_SIZE].isSuccess, 'The repeat');
  }

  @IsTest
  static void shouldStopPeople_WhenTheyCloseWithoutResponse() {
    CH_Complaint__c record = CH_TestData.createComplaint(
      CH_TestData.createCustomer(),
      1,
      9
    );
    record.Status__c = 'Closed';
    Database.SaveResult result = Database.update(record, false);
    Assert.isFalse(result.isSuccess(), 'The validation rule');
    record.Final_Response_Sent_Date__c = Date.today().addDays(-41);
    Assert.isFalse(
      Database.update(record, false).isSuccess(),
      'Sent before it was received'
    );
    record.Final_Response_Sent_Date__c = Date.today();
    record.Acknowledgement_Sent_Date__c = Date.today().addDays(2);
    Assert.isFalse(
      Database.update(record, false).isSuccess(),
      'Sent in the future'
    );
  }
}
