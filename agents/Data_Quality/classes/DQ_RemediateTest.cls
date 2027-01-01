@isTest
private class DQ_RemediateTest {
  @isTest
  static void updatesFieldSuccessfully() {
    Account acc = new Account(Name = 'Patch Me');
    insert acc;

    DQ_Remediate.Request req = new DQ_Remediate.Request();
    req.recordId = acc.Id;
    req.fieldName = 'Industry';
    req.newValue = 'Technology';

    Test.startTest();
    List<DQ_Remediate.Result> results = DQ_Remediate.execute(
      new List<DQ_Remediate.Request>{ req }
    );
    Test.stopTest();

    Assert.areEqual(1, results.size(), 'One result expected');
    DQ_Remediate.Result res = results[0];
    Assert.areEqual(true, res.isSuccess, 'Expected success');
    Assert.areEqual(null, res.errorMessage, 'No error expected');

    Account reloaded = [SELECT Industry FROM Account WHERE Id = :acc.Id];
    Assert.areEqual(
      'Technology',
      reloaded.Industry,
      'Field should have been updated'
    );
  }

  @isTest
  static void coercesNumericField() {
    Account acc = new Account(Name = 'Numeric Co');
    insert acc;

    DQ_Remediate.Request req = new DQ_Remediate.Request();
    req.recordId = acc.Id;
    req.fieldName = 'NumberOfEmployees';
    req.newValue = '250';

    Test.startTest();
    List<DQ_Remediate.Result> results = DQ_Remediate.execute(
      new List<DQ_Remediate.Request>{ req }
    );
    Test.stopTest();

    DQ_Remediate.Result res = results[0];
    Assert.areEqual(true, res.isSuccess, 'Expected success');
    Account reloaded = [
      SELECT NumberOfEmployees
      FROM Account
      WHERE Id = :acc.Id
    ];
    Assert.areEqual(250, reloaded.NumberOfEmployees, 'Numeric coercion');
  }

  @isTest
  static void blankInputsReturnError() {
    DQ_Remediate.Request req = new DQ_Remediate.Request();
    req.recordId = '';
    req.fieldName = '';
    req.newValue = 'x';

    Test.startTest();
    List<DQ_Remediate.Result> results = DQ_Remediate.execute(
      new List<DQ_Remediate.Request>{ req }
    );
    Test.stopTest();

    DQ_Remediate.Result res = results[0];
    Assert.areEqual(false, res.isSuccess, 'Expected failure');
    Assert.isTrue(
      res.errorMessage.contains('required'),
      'Expected required-fields error'
    );
  }

  @isTest
  static void unknownFieldReturnsError() {
    Account acc = new Account(Name = 'No Such Field Co');
    insert acc;

    DQ_Remediate.Request req = new DQ_Remediate.Request();
    req.recordId = acc.Id;
    req.fieldName = 'NotARealFieldXyz';
    req.newValue = 'x';

    Test.startTest();
    List<DQ_Remediate.Result> results = DQ_Remediate.execute(
      new List<DQ_Remediate.Request>{ req }
    );
    Test.stopTest();

    DQ_Remediate.Result res = results[0];
    Assert.areEqual(false, res.isSuccess, 'Expected failure');
    Assert.isTrue(
      res.errorMessage.contains('not found'),
      'Expected field-not-found error'
    );
  }

  @isTest
  static void invalidIdReturnsError() {
    DQ_Remediate.Request req = new DQ_Remediate.Request();
    req.recordId = 'not-an-id';
    req.fieldName = 'Industry';
    req.newValue = 'x';

    Test.startTest();
    List<DQ_Remediate.Result> results = DQ_Remediate.execute(
      new List<DQ_Remediate.Request>{ req }
    );
    Test.stopTest();

    DQ_Remediate.Result res = results[0];
    Assert.areEqual(false, res.isSuccess, 'Expected failure');
    Assert.isTrue(
      res.errorMessage.contains('Invalid record id'),
      'Expected invalid-id error'
    );
  }

  @isTest
  static void unsupportedObjectIsRejected() {
    Case c = new Case(Subject = 'Leave me alone');
    insert c;
    DQ_Remediate.Request req = new DQ_Remediate.Request();
    req.recordId = c.Id;
    req.fieldName = 'Subject';
    req.newValue = 'changed';
    DQ_Remediate.Result res = DQ_Remediate.execute(
      new List<DQ_Remediate.Request>{ req }
    )[0];
    Assert.isFalse(res.isSuccess, 'Only scanned objects may be changed');
    Assert.areEqual(
      'Leave me alone',
      [SELECT Subject FROM Case WHERE Id = :c.Id].Subject
    );
  }

  @isTest
  static void shouldExplainFormat_WhenValueIsNotANumber() {
    Account acct = new Account(Name = 'Format Test');
    insert acct;

    DQ_Remediate.Result result = remediate(
      acct.Id,
      'NumberOfEmployees',
      'many'
    );

    Assert.areEqual(false, result.isSuccess, 'Text is not a number');
    Assert.areEqual(
      'The value or record Id has the wrong format.',
      result.errorMessage,
      'The message should explain the problem'
    );
    Assert.isNull(
      [SELECT NumberOfEmployees FROM Account WHERE Id = :acct.Id]
      .NumberOfEmployees,
      'Nothing should be saved'
    );
  }

  @isTest
  static void shouldShowSaveError_WhenRecordNoLongerExists() {
    Account acct = new Account(Name = 'Deleted Test');
    insert acct;
    Id accountId = acct.Id;
    delete acct;

    DQ_Remediate.Result result = remediate(accountId, 'Industry', 'Energy');

    Assert.areEqual(false, result.isSuccess, 'A deleted record cannot change');
    Assert.isTrue(
      result.errorMessage.containsIgnoreCase('deleted'),
      'Salesforce explains why it was not saved: ' + result.errorMessage
    );
  }

  private static DQ_Remediate.Result remediate(
    Id recordId,
    String fieldName,
    String newValue
  ) {
    DQ_Remediate.Request request = new DQ_Remediate.Request();
    request.recordId = recordId;
    request.fieldName = fieldName;
    request.newValue = newValue;
    return DQ_Remediate.execute(new List<DQ_Remediate.Request>{ request })[0];
  }
}
