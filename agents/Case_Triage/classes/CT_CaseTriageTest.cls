@IsTest
private class CT_CaseTriageTest {
  private static final String QUEUE = 'CT Test Billing Queue';

  @TestSetup
  static void setup() {
    System.runAs(new User(Id = UserInfo.getUserId())) {
      Group q = new Group(Name = QUEUE, Type = 'Queue');
      insert q;
      insert new QueueSobject(QueueId = q.Id, SobjectType = 'Case');
    }
    Contact person = new Contact(LastName = 'Sample');
    insert person;
    insert new List<Case>{
      new Case(
        Subject = 'Invoice charged twice',
        Description = 'Charged two times in March.',
        ContactId = person.Id
      ),
      new Case(Subject = 'Charged twice on invoice', ContactId = person.Id),
      new Case(Subject = 'Reset my password', ContactId = person.Id),
      new Case(Subject = 'No customer details')
    };
  }
  private static Case getCase(String subject) {
    return [
      SELECT Id, CaseNumber, Priority, Type, OwnerId, Owner.Name
      FROM Case
      WHERE Subject = :subject
    ];
  }
  private static CT_CaseContext.Result context(String ref) {
    CT_CaseContext.Request r = new CT_CaseContext.Request();
    r.caseRef = ref;
    return CT_CaseContext.execute(new List<CT_CaseContext.Request>{ r })[0];
  }
  private static CT_ApplyTriage.Request request(String ref) {
    CT_ApplyTriage.Request r = new CT_ApplyTriage.Request();
    r.caseRef = ref;
    r.explanation = 'Customer was charged twice.';
    return r;
  }
  private static CT_ApplyTriage.Result apply(CT_ApplyTriage.Request r) {
    return CT_ApplyTriage.execute(new List<CT_ApplyTriage.Request>{ r })[0];
  }
  /** An active priority other than the current one, whatever the org calls it. */
  private static String otherPriority(String current) {
    for (String p : CT_CaseContext.values(Case.Priority)) {
      if (p != current) {
        return p;
      }
    }
    return null;
  }

  @IsTest
  static void listsNewCases() {
    CT_ListNewCases.Request all = new CT_ListNewCases.Request();
    all.queueName = 'All';
    CT_ListNewCases.Request none = new CT_ListNewCases.Request();
    none.queueName = 'No such queue';
    CT_ListNewCases.Request empty = new CT_ListNewCases.Request();
    empty.queueName = QUEUE;
    List<CT_ListNewCases.Result> res = CT_ListNewCases.execute(
      new List<CT_ListNewCases.Request>{ all, none, empty }
    );
    Assert.isTrue(res[0].isSuccess, 'Error: ' + res[0].errorMessage);
    Assert.isTrue(
      res[0].casesSummary.contains('Reset my password'),
      res[0].casesSummary
    );
    Assert.isTrue(res[1].casesSummary.startsWith('No queue named'));
    Assert.isTrue(res[1].casesSummary.contains(QUEUE));
    Assert.isTrue(res[2].casesSummary.startsWith('No open cases'));
  }

  @IsTest
  static void contextFindsOnlyRealDuplicates() {
    Case c = getCase('Invoice charged twice');
    CT_CaseContext.Result res = context(c.CaseNumber);
    Assert.isTrue(res.isSuccess, 'Error: ' + res.errorMessage);
    Assert.areEqual(String.valueOf(c.Id), res.caseId);
    Assert.isTrue(res.caseSummary.contains('two times in March'));
    Assert.isTrue(res.duplicates.contains('Charged twice on invoice'));
    Assert.isFalse(res.duplicates.contains('password'));
    Assert.isTrue(res.allowedValues.contains(QUEUE));
    // By Id, and without leading zeros
    Assert.areEqual(res.caseId, context(c.Id).caseId);
    Assert.areEqual(
      res.caseId,
      context(String.valueOf(Integer.valueOf(c.CaseNumber))).caseId
    );
  }

  @IsTest
  static void duplicatesNeedACustomer() {
    Assert.isTrue(
      context(getCase('No customer details').Id)
        .duplicates.startsWith('Not checked')
    );
  }

  @IsTest
  static void unknownCaseIsReported() {
    for (
      String ref : new List<String>{ '99999999', 'not a case', '500xyz', '' }
    ) {
      CT_CaseContext.Result res = context(ref);
      Assert.isFalse(res.isSuccess, ref);
      Assert.isTrue(res.errorMessage.startsWith('No case found'));
      // The agent script checks for a blank, not a null.
      Assert.areEqual('', res.caseSummary);
      Assert.isFalse(apply(request(ref)).isSuccess);
    }
  }

  @IsTest
  static void triageSavesValuesQueueAndReason() {
    Case before = getCase('Invoice charged twice');
    CT_ApplyTriage.Request r = request(before.CaseNumber);
    r.priority = otherPriority(before.Priority).toUpperCase();
    r.queueName = QUEUE.toLowerCase();
    Test.startTest();
    CT_ApplyTriage.Result res = apply(r);
    Test.stopTest();
    Assert.isTrue(res.isSuccess, 'Error: ' + res.errorMessage);
    Case saved = getCase('Invoice charged twice');
    Assert.areEqual(otherPriority(before.Priority), saved.Priority);
    Assert.areEqual(QUEUE, saved.Owner.Name);
    CaseComment note = [
      SELECT CommentBody, IsPublished
      FROM CaseComment
      WHERE ParentId = :saved.Id
    ];
    Assert.isFalse(note.IsPublished, 'The reason must stay internal');
    Assert.isTrue(note.CommentBody.contains('charged twice'));
    // The same request again changes nothing and adds no second comment.
    Assert.isFalse(apply(r).isSuccess);
    Assert.areEqual(1, [SELECT COUNT() FROM CaseComment]);
  }

  @IsTest
  static void invalidValuesSaveNothing() {
    Case before = getCase('Invoice charged twice');
    CT_ApplyTriage.Request badQueue = request(before.Id);
    badQueue.priority = otherPriority(before.Priority);
    badQueue.queueName = 'Nowhere';
    CT_ApplyTriage.Request badPriority = request(before.Id);
    badPriority.priority = 'Extremely urgent';
    CT_ApplyTriage.Request noReason = request(before.Id);
    noReason.priority = otherPriority(before.Priority);
    noReason.explanation = ' ';
    for (
      CT_ApplyTriage.Result res : CT_ApplyTriage.execute(
        new List<CT_ApplyTriage.Request>{ badQueue, badPriority, noReason }
      )
    ) {
      Assert.isFalse(res.isSuccess);
      Assert.isTrue(res.errorMessage.startsWith('Nothing was saved.'));
    }
    Assert.areEqual(before.Priority, getCase('Invoice charged twice').Priority);
    Assert.areEqual(0, [SELECT COUNT() FROM CaseComment]);
  }

  @IsTest
  static void closedCaseIsNotChanged() {
    Case c = getCase('Invoice charged twice');
    c.Status = [
      SELECT ApiName
      FROM CaseStatus
      WHERE IsClosed = TRUE
      LIMIT 1
    ]
    .ApiName;
    update c;
    CT_ApplyTriage.Request r = request(c.Id);
    r.priority = otherPriority(c.Priority);
    Assert.isTrue(apply(r).errorMessage.contains('closed'));
  }

  @IsTest
  static void packagedPermissionSetIsEnough() {
    Profile p = [
      SELECT Id
      FROM Profile
      WHERE Name = 'Minimum Access - Salesforce'
    ];
    User rep = new User(
      LastName = 'Triage Rep',
      Alias = 'ctrep',
      Email = 'rep@example.com',
      Username = 'ct.rep.' + Crypto.getRandomInteger() + '@example.com',
      ProfileId = p.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'GMT'
    );
    insert rep;
    insert new PermissionSetAssignment(
      AssigneeId = rep.Id,
      PermissionSetId = [
        SELECT Id
        FROM PermissionSet
        WHERE Name = 'Case_Triage_Access'
      ]
      .Id
    );
    System.runAs(rep) {
      Case own = new Case(Subject = 'Owned by the rep');
      insert own;
      CT_CaseContext.Result found = context(own.Id);
      Assert.isTrue(found.isSuccess, 'Error: ' + found.errorMessage);
      CT_ApplyTriage.Request r = request(own.Id);
      r.priority = otherPriority(getCase('Owned by the rep').Priority);
      r.queueName = QUEUE;
      CT_ApplyTriage.Result res = apply(r);
      Assert.isTrue(res.isSuccess, 'Error: ' + res.errorMessage);
    }
  }
}
