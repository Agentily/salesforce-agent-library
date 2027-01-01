/** Tests what service reps can do with, and without, the packaged permission set. */
@IsTest
private class PO_AccessTest {
  private static void assertHas(String text, String expected) {
    Assert.isTrue(
      text.contains(expected),
      expected + ' is missing in: ' + text
    );
  }

  /** Gives a rep one customer with a matching case, whatever the org's sharing. */
  private static Contact createCustomerOf(User rep) {
    Contact person = PO_TestData.createContact('Ash');
    Case record = PO_TestData.createKeywordCases(
      new List<Contact>{ person }
    )[0];
    update new Account(Id = person.AccountId, OwnerId = rep.Id);
    update new Contact(Id = person.Id, OwnerId = rep.Id);
    update new Case(Id = record.Id, OwnerId = rep.Id);
    return person;
  }

  @IsTest
  static void shouldPrepareAndSave_WhenRepHasPermissionSet() {
    User rep = PO_TestData.createRep(PO_TestData.ACCESS);
    PO_TestData.createIssue();
    createCustomerOf(rep);
    System.runAs(rep) {
      assertHas(PO_TestData.listIssues('1').issueList, 'you can see: 1.');
      Assert.isTrue(
        PO_TestData.explain(PO_TestData.ISSUE_TITLE).isSuccess,
        'Explain'
      );
      PO_FindCustomers.Result found = PO_TestData.findCustomers(
        PO_TestData.ISSUE_TITLE,
        '1'
      );
      assertHas(found.customerList, '1. Ash (Alder Example Ltd)');
      Assert.isFalse(
        found.customerList.contains('Not read'),
        'Every rule can be read: ' + found.customerList
      );
      PO_SaveUpdates.Result saved = PO_TestData.save(
        PO_TestData.prepare('all', '')
      );
      Assert.isTrue(saved.isSuccess, saved.errorMessage);
      assertHas(
        PO_TestData.getStatus(PO_TestData.ISSUE_TITLE).statusReport,
        'Prepared: 1'
      );
    }
  }

  @IsTest
  static void shouldStopSecondDraft_WhenColleaguePreparedOne() {
    User rep = PO_TestData.createRep(PO_TestData.ACCESS);
    PO_Service_Issue__c issue = PO_TestData.createIssue();
    Contact person = createCustomerOf(rep);
    insert new PO_Outreach__c(
      Service_Issue__c = issue.Id,
      Contact__c = person.Id,
      Outreach_Key__c = PO_SafetyChecks.getDraftKey(issue.Id, person.Id)
    );
    System.runAs(rep) {
      assertHas(
        PO_TestData.prepare('all', '').errorMessage,
        '1 already had an update prepared'
      );
      assertHas(
        PO_TestData.getStatus(PO_TestData.ISSUE_TITLE).statusReport,
        'Outreach records you can see: 0.'
      );
    }
  }

  @IsTest
  static void shouldExplainPlainly_WhenRepHasNoAccess() {
    User rep = PO_TestData.createRep(null);
    PO_Service_Issue__c issue = PO_TestData.createIssue();
    System.runAs(rep) {
      Assert.areEqual(
        PO_Text.UNAVAILABLE,
        PO_TestData.listIssues('1').errorMessage,
        'List'
      );
      Assert.areEqual(
        PO_Text.UNAVAILABLE,
        PO_TestData.explain(issue.Id).errorMessage,
        'Explain'
      );
      Assert.areEqual(
        PO_Text.UNAVAILABLE,
        PO_TestData.findCustomers(issue.Id, '1').errorMessage,
        'Customers'
      );
      Assert.areEqual(
        PO_Text.UNAVAILABLE,
        PO_TestData.prepare('all', '').errorMessage,
        'Prepare'
      );
      Assert.areEqual(
        PO_Text.UNAVAILABLE,
        PO_TestData.getStatus(issue.Id).errorMessage,
        'Status'
      );
    }
  }

  @IsTest
  static void shouldSaveNothing_WhenRepHasNoAccess() {
    User rep = PO_TestData.createRep(null);
    PO_Service_Issue__c issue = PO_TestData.createIssue();
    PO_PrepareUpdates.Result shown = new PO_PrepareUpdates.Result();
    shown.issueId = issue.Id;
    System.runAs(rep) {
      Assert.areEqual(
        'Nothing was saved. ' + PO_Text.UNAVAILABLE,
        PO_TestData.save(shown).errorMessage,
        'Save'
      );
    }
    Assert.areEqual(0, [SELECT COUNT() FROM PO_Outreach__c], 'No records');
  }

  /** Grants everything except some parts of the packaged permission set. */
  private static User createRepWithout(String objectName, String fieldName) {
    User rep = PO_TestData.createRep(null);
    System.runAs(new User(Id = UserInfo.getUserId())) {
      PermissionSet partial = new PermissionSet(
        Name = 'PO_Partial_Example',
        Label = 'PO Partial Example'
      );
      insert partial;
      Map<String, ObjectPermissions> objectsByName = new Map<String, ObjectPermissions>();
      for (ObjectPermissions item : [
        SELECT SobjectType, PermissionsRead, PermissionsCreate
        FROM ObjectPermissions
        WHERE Parent.Name = :PO_TestData.ACCESS AND SobjectType != :objectName
      ]) {
        objectsByName.put(
          item.SobjectType,
          new ObjectPermissions(
            ParentId = partial.Id,
            SobjectType = item.SobjectType,
            PermissionsRead = true,
            PermissionsCreate = item.PermissionsCreate
          )
        );
      }
      // Objects that others depend on come first.
      List<ObjectPermissions> ordered = new List<ObjectPermissions>{
        objectsByName.remove('Account'),
        objectsByName.remove('Contact')
      };
      ordered.addAll(objectsByName.values());
      insert ordered;
      List<FieldPermissions> fields = new List<FieldPermissions>();
      for (FieldPermissions item : [
        SELECT SobjectType, Field, PermissionsEdit
        FROM FieldPermissions
        WHERE
          Parent.Name = :PO_TestData.ACCESS
          AND SobjectType != :objectName
          AND Field != :fieldName
      ]) {
        fields.add(
          new FieldPermissions(
            ParentId = partial.Id,
            SobjectType = item.SobjectType,
            Field = item.Field,
            PermissionsRead = true,
            PermissionsEdit = item.PermissionsEdit
          )
        );
      }
      insert fields;
      insert new PermissionSetAssignment(
        AssigneeId = rep.Id,
        PermissionSetId = partial.Id
      );
    }
    return rep;
  }

  @IsTest
  static void shouldPrepareNothing_WhenOptOutCanNotBeRead() {
    User rep = createRepWithout(null, 'Contact.HasOptedOutOfEmail');
    PO_TestData.createIssue();
    createCustomerOf(rep);
    System.runAs(rep) {
      PO_PrepareUpdates.Result result = PO_TestData.prepare('all', '');
      assertHas(
        result.errorMessage,
        'Email addresses and email opt-out could not be read'
      );
      Assert.areEqual('', result.proposal, 'No draft');
    }
  }

  @IsTest
  static void shouldSayWhatWasNotRead_WhenAssetsAreHidden() {
    User rep = createRepWithout('Asset', null);
    PO_TestData.createIssue();
    createCustomerOf(rep);
    System.runAs(rep) {
      PO_FindCustomers.Result result = PO_TestData.findCustomers(
        PO_TestData.ISSUE_TITLE,
        '1'
      );
      assertHas(
        result.customerList + result.errorMessage,
        'Not read: you have no access to assets of the product.'
      );
    }
  }
}
