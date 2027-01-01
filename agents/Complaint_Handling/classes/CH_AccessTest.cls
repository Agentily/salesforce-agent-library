/** Tests what users can do with, and without, the packaged permission set. */
@IsTest
private class CH_AccessTest {
  // The user owns the customer, as a sharing setting might give access.
  private static Contact createCustomerFor(User person) {
    Contact customer = CH_TestData.createCustomer();
    update new Account(Id = customer.AccountId, OwnerId = person.Id);
    update new Contact(Id = customer.Id, OwnerId = person.Id);
    return customer;
  }

  private static CH_CheckComplaint.Result check(Id customerId) {
    return CH_CheckComplaint.execute(
      new List<CH_CheckComplaint.Request>{ CH_TestData.askCheck(customerId) }
    )[0];
  }

  private static CH_GetComplaint.Result get(String reference) {
    CH_GetComplaint.Request request = new CH_GetComplaint.Request();
    request.complaintRef = reference;
    return CH_GetComplaint.execute(
      new List<CH_GetComplaint.Request>{ request }
    )[0];
  }

  private static CH_ListDueComplaints.Result listDue() {
    return CH_ListDueComplaints.execute(
      new List<CH_ListDueComplaints.Request>{
        new CH_ListDueComplaints.Request()
      }
    )[0];
  }

  private static CH_CheckUpdate.Result checkNote(String reference) {
    return CH_CheckUpdate.execute(
      new List<CH_CheckUpdate.Request>{
        CH_TestData.askUpdate(reference, 'In Progress', 'A note', 'yes')
      }
    )[0];
  }

  private static CH_PrepareDraft.Result prepare(String reference) {
    return CH_PrepareDraft.execute(
      new List<CH_PrepareDraft.Request>{
        CH_TestData.askDraft(reference, 'acknowledgement', null, null)
      }
    )[0];
  }

  @IsTest
  static void shouldDoEverything_WhenUserHasOnlyThePermissionSet() {
    User person = CH_TestData.createUser(CH_TestData.ACCESS);
    Contact customer = createCustomerFor(person);
    System.runAs(person) {
      CH_LogComplaint.Result logged = CH_LogComplaint.execute(
        new List<CH_LogComplaint.Request>{
          CH_TestData.askLog(check(customer.Id))
        }
      )[0];
      Assert.isTrue(logged.isSuccess, 'Log: ' + logged.errorMessage);
      CH_SaveUpdate.Result updated = CH_SaveUpdate.execute(
        new List<CH_SaveUpdate.Request>{
          CH_TestData.askSaveUpdate(checkNote(logged.complaintNumber))
        }
      )[0];
      Assert.isTrue(updated.isSuccess, 'Update: ' + updated.errorMessage);
      CH_SaveDraft.Result drafted = CH_SaveDraft.execute(
        new List<CH_SaveDraft.Request>{
          CH_TestData.askSaveDraft(prepare(logged.complaintNumber))
        }
      )[0];
      Assert.isTrue(drafted.isSuccess, 'Draft: ' + drafted.errorMessage);
      CH_GetComplaint.Result shown = get(logged.complaintNumber);
      Assert.isTrue(shown.isSuccess, 'View: ' + shown.errorMessage);
      Assert.isTrue(listDue().isSuccess, 'List: ' + listDue().errorMessage);
    }
  }

  @IsTest
  static void shouldHideComplaint_WhenItIsNotShared() {
    User person = CH_TestData.createUser(CH_TestData.ACCESS);
    Contact customer = createCustomerFor(person);
    CH_Complaint__c hidden = CH_TestData.createComplaint(customer, -2, -1);
    System.runAs(person) {
      Assert.areEqual(
        CH_ComplaintFinder.NOT_FOUND,
        get(hidden.Name).errorMessage,
        'By number'
      );
      Assert.areEqual(
        CH_ComplaintFinder.NOT_FOUND,
        checkNote(hidden.Id).errorMessage,
        'By Id'
      );
      Assert.isTrue(
        listDue().complaintList.contains('are overdue: 0.'),
        'Not in the list'
      );
      Assert.isFalse(
        check(customer.Id).summary.contains(hidden.Name),
        'Not named as a duplicate'
      );
    }
  }

  @IsTest
  static void shouldSaveNothing_WhenComplaintIsReadOnly() {
    User person = CH_TestData.createUser(CH_TestData.ACCESS);
    CH_Complaint__c record = CH_TestData.createComplaint(
      createCustomerFor(person),
      1,
      9
    );
    insert new CH_Complaint__Share(
      ParentId = record.Id,
      UserOrGroupId = person.Id,
      AccessLevel = 'Read'
    );
    System.runAs(person) {
      Assert.isTrue(get(record.Id).isSuccess, 'Can be read');
      CH_SaveUpdate.Result result = CH_SaveUpdate.execute(
        new List<CH_SaveUpdate.Request>{
          CH_TestData.askSaveUpdate(checkNote(record.Id))
        }
      )[0];
      Assert.isFalse(result.isSuccess, 'Can\'t be changed');
      Assert.areEqual('', result.message, 'No false success');
      CH_SaveDraft.Result drafted = CH_SaveDraft.execute(
        new List<CH_SaveDraft.Request>{
          CH_TestData.askSaveDraft(prepare(record.Id))
        }
      )[0];
      Assert.isFalse(drafted.isSuccess, 'No draft either');
    }
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM CH_Complaint_Entry__c],
      'Nothing saved'
    );
  }

  @IsTest
  static void shouldExplainPlainly_WhenUserHasNoAccess() {
    User person = CH_TestData.createUser(null);
    System.runAs(person) {
      for (
        String message : new List<String>{
          listDue().errorMessage,
          get('CMP-00001').errorMessage,
          check(null).errorMessage,
          checkNote('CMP-00001').errorMessage,
          prepare('CMP-00001').errorMessage
        }
      ) {
        Assert.isTrue(
          message == CH_TextRules.UNAVAILABLE ||
          message.startsWith('Who complained?'),
          'No internals: ' + message
        );
      }
    }
  }

  @IsTest
  static void shouldSaveNothing_WhenUserHasNoAccess() {
    Contact customer = CH_TestData.createCustomer();
    CH_Complaint__c record = CH_TestData.createComplaint(customer, 1, 9);
    CH_LogComplaint.Request toLog = CH_TestData.askLog(check(null));
    toLog.customerRef = customer.Id;
    CH_CheckUpdate.Result toUpdate = new CH_CheckUpdate.Result();
    toUpdate.complaintId = record.Id;
    CH_PrepareDraft.Result toDraft = new CH_PrepareDraft.Result();
    toDraft.complaintId = record.Id;
    User person = CH_TestData.createUser(null);
    System.runAs(person) {
      Assert.areEqual(
        'The complaint was not logged. ' + CH_TextRules.UNAVAILABLE,
        CH_LogComplaint.execute(new List<CH_LogComplaint.Request>{ toLog })[0]
          .errorMessage,
        'Log'
      );
      Assert.areEqual(
        'Nothing was saved. ' + CH_TextRules.UNAVAILABLE,
        CH_SaveUpdate.execute(
            new List<CH_SaveUpdate.Request>{
              CH_TestData.askSaveUpdate(toUpdate)
            }
          )[0]
          .errorMessage,
        'Update'
      );
      Assert.areEqual(
        'The draft was not saved. ' + CH_TextRules.UNAVAILABLE,
        CH_SaveDraft.execute(
            new List<CH_SaveDraft.Request>{ CH_TestData.askSaveDraft(toDraft) }
          )[0]
          .errorMessage,
        'Draft'
      );
    }
  }

  @IsTest
  static void shouldKeepDecisionForLeads_WhenPermissionSetsAreCompared() {
    Map<String, Boolean> canDecide = new Map<String, Boolean>();
    for (FieldPermissions access : [
      SELECT Parent.Name, PermissionsEdit
      FROM FieldPermissions
      WHERE
        Field = 'CH_Complaint__c.Decision__c'
        AND Parent.Name IN ('CH_Complaint_Handling_Access', 'CH_Complaint_Lead')
    ]) {
      canDecide.put(access.Parent.Name, access.PermissionsEdit);
    }
    Assert.isFalse(canDecide.get(CH_TestData.ACCESS), 'Agent users read it');
    Assert.isTrue(canDecide.get('CH_Complaint_Lead'), 'Leads record it');
  }
}
