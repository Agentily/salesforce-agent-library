@isTest
private class DQ_CompletenessScanTest {
  @isTest
  static void reportsMissingFieldsAndOffenders() {
    insert new List<Account>{
      // fully populated
      new Account(
        Name = 'Complete Co',
        Industry = 'Technology',
        Phone = '123',
        Website = 'https://x.com',
        BillingCity = 'Berlin'
      ),
      // missing everything but name
      new Account(Name = 'Empty Co'),
      // partially populated
      new Account(Name = 'Partial Co', Industry = 'Retail')
    };

    DQ_CompletenessScan.Request req = new DQ_CompletenessScan.Request();
    req.objectName = 'Account';

    Test.startTest();
    List<DQ_CompletenessScan.Result> results = DQ_CompletenessScan.execute(
      new List<DQ_CompletenessScan.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'One result expected');
    DQ_CompletenessScan.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assert(
      res.completenessSummary.contains('Industry'),
      'Summary should list the Industry field'
    );
    System.assert(
      res.completenessSummary.contains('Top offenders'),
      'Summary should include top offenders'
    );
    System.assert(
      res.completenessSummary.contains('Empty Co'),
      'Empty Co should be a top offender'
    );
  }

  @isTest
  static void defaultsToAccountWhenBlank() {
    insert new Account(Name = 'Blank Default Co');

    DQ_CompletenessScan.Request req = new DQ_CompletenessScan.Request();

    Test.startTest();
    List<DQ_CompletenessScan.Result> results = DQ_CompletenessScan.execute(
      new List<DQ_CompletenessScan.Request>{ req }
    );
    Test.stopTest();

    DQ_CompletenessScan.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assert(
      res.completenessSummary.contains('Account'),
      'Should have defaulted to Account'
    );
  }

  @isTest
  static void allPopulatedMessage() {
    insert new Contact(
      LastName = 'Full',
      Email = 'full@example.com',
      Phone = '999',
      Title = 'CEO',
      MailingCity = 'Munich'
    );

    DQ_CompletenessScan.Request req = new DQ_CompletenessScan.Request();
    req.objectName = 'Contact';

    Test.startTest();
    List<DQ_CompletenessScan.Result> results = DQ_CompletenessScan.execute(
      new List<DQ_CompletenessScan.Request>{ req }
    );
    Test.stopTest();

    DQ_CompletenessScan.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assert(
      res.completenessSummary.contains('all evaluated records have') ||
      res.completenessSummary.contains('All evaluated records have'),
      'Expected all-populated message'
    );
  }

  @isTest
  static void unsupportedObjectReturnsError() {
    DQ_CompletenessScan.Request req = new DQ_CompletenessScan.Request();
    req.objectName = 'Opportunity';

    Test.startTest();
    List<DQ_CompletenessScan.Result> results = DQ_CompletenessScan.execute(
      new List<DQ_CompletenessScan.Request>{ req }
    );
    Test.stopTest();

    DQ_CompletenessScan.Result res = results[0];
    System.assertEquals(false, res.isSuccess, 'Expected failure');
    System.assert(
      res.errorMessage.contains('supports Account and Contact'),
      'Expected unsupported-object error'
    );
  }
}
