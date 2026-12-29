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

    System.assertEquals(1, results.size(), 'One result expected');
    DQ_Remediate.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assertEquals(null, res.errorMessage, 'No error expected');

    Account reloaded = [SELECT Industry FROM Account WHERE Id = :acc.Id];
    System.assertEquals(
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
    System.assertEquals(true, res.isSuccess, 'Expected success');
    Account reloaded = [
      SELECT NumberOfEmployees
      FROM Account
      WHERE Id = :acc.Id
    ];
    System.assertEquals(250, reloaded.NumberOfEmployees, 'Numeric coercion');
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
    System.assertEquals(false, res.isSuccess, 'Expected failure');
    System.assert(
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
    System.assertEquals(false, res.isSuccess, 'Expected failure');
    System.assert(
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
    System.assertEquals(false, res.isSuccess, 'Expected failure');
    System.assert(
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
}
