@IsTest
private class SR_ServiceRepTest {
  private static final String INTERNAL_TEXT = 'Billing owes a refund';
  private static final String PUBLIC_TEXT = 'We are looking into it';

  @TestSetup
  static void makeData() {
    Account a = new Account(Name = 'Sample Account');
    insert a;
    List<Case> cases = new List<Case>{
      new Case(
        Subject = 'Export times out',
        Description = 'The nightly export stops after ten minutes.',
        Status = 'New',
        Priority = 'High',
        AccountId = a.Id
      ),
      new Case(
        Subject = 'Export fails on large files',
        Status = 'Closed',
        AccountId = a.Id
      ),
      new Case(Subject = 'Unrelated', Status = 'New')
    };
    insert cases;
    insert new List<CaseComment>{
      new CaseComment(
        ParentId = cases[0].Id,
        CommentBody = INTERNAL_TEXT,
        IsPublished = false
      ),
      new CaseComment(
        ParentId = cases[0].Id,
        CommentBody = PUBLIC_TEXT,
        IsPublished = true
      ),
      new CaseComment(
        ParentId = cases[1].Id,
        CommentBody = 'Fixed by splitting the file'
      )
    };
    insert new Task(
      WhatId = cases[0].Id,
      Subject = 'Call engineering',
      Status = 'Not Started',
      ActivityDate = Date.today()
    );
    insert new EmailMessage(
      ParentId = cases[0].Id,
      Incoming = true,
      Subject = 'Any news?',
      TextBody = 'Still failing today',
      MessageDate = System.now()
    );
  }

  private static Case mainCase() {
    return [SELECT Id, CaseNumber FROM Case WHERE Subject = 'Export times out'];
  }

  private static SR_CaseContext.Result read(String ref) {
    SR_CaseContext.Request r = new SR_CaseContext.Request();
    r.caseRef = ref;
    return SR_CaseContext.execute(new List<SR_CaseContext.Request>{ r })[0];
  }

  private static SR_RelatedCases.Result related(String ref) {
    SR_RelatedCases.Request r = new SR_RelatedCases.Request();
    r.caseRef = ref;
    return SR_RelatedCases.execute(new List<SR_RelatedCases.Request>{ r })[0];
  }

  private static SR_SaveNote.Result save(String ref, String type, String text) {
    SR_SaveNote.Request r = new SR_SaveNote.Request();
    r.caseRef = ref;
    r.noteType = type;
    r.noteText = text;
    return SR_SaveNote.execute(new List<SR_SaveNote.Request>{ r })[0];
  }

  @IsTest
  static void readsCaseByIdAndByShortNumber() {
    Case c = mainCase();
    SR_CaseContext.Result byId = read(c.Id);
    Assert.isTrue(byId.isSuccess, 'Error: ' + byId.errorMessage);
    for (
      String expected : new List<String>{
        'nightly export',
        INTERNAL_TEXT,
        PUBLIC_TEXT,
        'Still failing today',
        'Call engineering'
      }
    ) {
      Assert.isTrue(byId.context.contains(expected), 'Missing: ' + expected);
    }
    SR_CaseContext.Result byNumber = read(
      '#' + String.valueOf(Integer.valueOf(c.CaseNumber))
    );
    Assert.areEqual(byId.caseLabel, byNumber.caseLabel, 'Same case expected');
  }

  @IsTest
  static void publicContextLeavesOutInternalInformation() {
    SR_CaseContext.Result res = read(mainCase().Id);
    Assert.isTrue(res.publicContext.contains(PUBLIC_TEXT), 'Public comment');
    Assert.isFalse(res.publicContext.contains(INTERNAL_TEXT), 'Internal leak');
    Assert.isFalse(res.publicContext.contains('Call engineering'), 'Task leak');
  }

  @IsTest
  static void emptySectionsSaySo() {
    SR_CaseContext.Result res = read(
      [SELECT Id FROM Case WHERE Subject = 'Unrelated'].Id
    );
    Assert.isTrue(res.context.contains('none on record'), res.context);
    Assert.isTrue(res.context.contains('Contact: not set'), res.context);
  }

  @IsTest
  static void badReferencesFailCleanly() {
    Id accountId = [SELECT Id FROM Account LIMIT 1].Id;
    for (
      String ref : new List<String>{
        null,
        ' ',
        'not-a-case',
        '99999999',
        accountId
      }
    ) {
      SR_CaseContext.Result res = read(ref);
      Assert.isFalse(res.isSuccess, 'Should fail: ' + ref);
      Assert.isNotNull(res.errorMessage, 'Should explain: ' + ref);
      Assert.areEqual('', res.context, 'Script needs blank, not null');
      Assert.areEqual('', related(ref).relatedCases, 'Blank, not null');
      Assert.isFalse(related(ref).isSuccess, 'Related should fail: ' + ref);
      Assert.isFalse(save(ref, 'note', 'x').isSuccess, 'Save should fail');
    }
  }

  @IsTest
  static void findsCustomerAndSimilarCases() {
    SR_RelatedCases.Result res = related(mainCase().Id);
    Assert.isTrue(res.isSuccess, 'Error: ' + res.errorMessage);
    Assert.isTrue(
      res.relatedCases.contains('splitting the file'),
      'Resolution'
    );
    Assert.isFalse(res.relatedCases.contains('Unrelated'), 'Other customer');
  }

  @IsTest
  static void caseWithoutCustomerDoesNotMatchOthers() {
    SR_RelatedCases.Result res = related(
      [SELECT Id FROM Case WHERE Subject = 'Unrelated'].Id
    );
    Assert.isTrue(res.relatedCases.contains('no contact or account'), 'Blank');
    Assert.isTrue(res.relatedCases.contains('none found'), 'No match');
  }

  @IsTest
  static void savesInternalCommentWithHeading() {
    SR_SaveNote.Result reply = save(mainCase().Id, 'draft reply', 'Hello');
    SR_SaveNote.Result note = save(mainCase().Id, 'note', 'Called back');
    Assert.isTrue(reply.isSuccess, 'Error: ' + reply.errorMessage);
    Assert.isTrue(note.isSuccess, 'Error: ' + note.errorMessage);
    CaseComment saved = [
      SELECT CommentBody, IsPublished
      FROM CaseComment
      WHERE Id = :reply.commentId
    ];
    Assert.isFalse(saved.IsPublished, 'Must stay internal');
    Assert.isTrue(
      saved.CommentBody.startsWith('DRAFT REPLY - NOT SENT'),
      'Heading'
    );
  }

  @IsTest
  static void rejectsBlankAndLongText() {
    Integer before = [SELECT COUNT() FROM CaseComment];
    Assert.isFalse(save(mainCase().Id, 'note', ' ').isSuccess, 'Blank');
    SR_SaveNote.Result tooLong = save(
      mainCase().Id,
      'note',
      'é'.repeat(SR_SaveNote.MAX_BYTES / 2)
    );
    Assert.isTrue(tooLong.errorMessage.contains('too long'), 'Bytes counted');
    Assert.areEqual(before, [SELECT COUNT() FROM CaseComment], 'None saved');
  }

  @IsTest
  static void permissionSetIsEnoughAndIsNeeded() {
    User rep = new User(
      Alias = 'srrep',
      Email = 'rep@example.com',
      Username = 'sr.rep.' + System.currentTimeMillis() + '@example.com',
      LastName = 'Rep',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'GMT',
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name = 'Minimum Access - Salesforce'
      ]
      .Id
    );
    insert rep;
    Case c = mainCase();
    System.runAs(rep) {
      Assert.isFalse(read(c.Id).isSuccess, 'No access without the set');
    }
    insert new PermissionSetAssignment(
      AssigneeId = rep.Id,
      PermissionSetId = [
        SELECT Id
        FROM PermissionSet
        WHERE Name = 'Service_Rep_Assistant_Access'
      ]
      .Id
    );
    // runAs keeps the case update apart from the permission change above.
    System.runAs(new User(Id = UserInfo.getUserId())) {
      update new Case(Id = c.Id, OwnerId = rep.Id);
    }
    System.runAs(rep) {
      SR_CaseContext.Result res = read(c.Id);
      Assert.isTrue(res.isSuccess, 'Error: ' + res.errorMessage);
      Assert.isFalse(res.context.contains('Could not be read'), res.context);
      Assert.isTrue(
        related(c.Id).isSuccess,
        'Error: ' + related(c.Id).errorMessage
      );
      SR_SaveNote.Result saved = save(c.Id, 'note', 'Saved by a rep');
      Assert.isTrue(saved.isSuccess, 'Error: ' + saved.errorMessage);
    }
  }
}
