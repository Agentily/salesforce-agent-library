@isTest
private class DQ_DuplicateScanTest {
  @isTest
  static void findsAccountDuplicatesByName() {
    insert new List<Account>{
      new Account(Name = 'Acme Corp'),
      new Account(Name = 'Acme Corp'),
      new Account(Name = 'Acme Corp'),
      new Account(Name = 'Unique Co')
    };

    DQ_DuplicateScan.Request req = new DQ_DuplicateScan.Request();
    req.objectName = 'Account';

    Test.startTest();
    List<DQ_DuplicateScan.Result> results = DQ_DuplicateScan.execute(
      new List<DQ_DuplicateScan.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'One result expected');
    DQ_DuplicateScan.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assertEquals('1', res.matchCount, 'Expected one duplicate group');
    System.assert(
      res.duplicatesSummary.contains('Acme Corp'),
      'Summary should name the duplicate key'
    );
  }

  @isTest
  static void defaultsToAccountWhenBlank() {
    insert new List<Account>{
      new Account(Name = 'Dup Blank'),
      new Account(Name = 'Dup Blank')
    };

    DQ_DuplicateScan.Request req = new DQ_DuplicateScan.Request();

    Test.startTest();
    List<DQ_DuplicateScan.Result> results = DQ_DuplicateScan.execute(
      new List<DQ_DuplicateScan.Request>{ req }
    );
    Test.stopTest();

    DQ_DuplicateScan.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assert(
      res.duplicatesSummary.contains('Account'),
      'Should have defaulted to Account'
    );
  }

  @isTest
  static void findsContactDuplicatesByEmail() {
    insert new List<Contact>{
      new Contact(LastName = 'A', Email = 'dup@example.com'),
      new Contact(LastName = 'B', Email = 'dup@example.com'),
      new Contact(LastName = 'C', Email = 'solo@example.com')
    };

    DQ_DuplicateScan.Request req = new DQ_DuplicateScan.Request();
    req.objectName = 'contact'; // lowercase — exercises case-insensitive match

    Test.startTest();
    List<DQ_DuplicateScan.Result> results = DQ_DuplicateScan.execute(
      new List<DQ_DuplicateScan.Request>{ req }
    );
    Test.stopTest();

    DQ_DuplicateScan.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assertEquals('1', res.matchCount, 'Expected one duplicate group');
    System.assert(
      res.duplicatesSummary.contains('dup@example.com'),
      'Summary should name the duplicate email'
    );
  }

  @isTest
  static void noDuplicatesMessage() {
    insert new List<Account>{
      new Account(Name = 'Only One'),
      new Account(Name = 'Only Two')
    };

    DQ_DuplicateScan.Request req = new DQ_DuplicateScan.Request();
    req.objectName = 'Account';

    Test.startTest();
    List<DQ_DuplicateScan.Result> results = DQ_DuplicateScan.execute(
      new List<DQ_DuplicateScan.Request>{ req }
    );
    Test.stopTest();

    DQ_DuplicateScan.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assertEquals('0', res.matchCount, 'Expected zero groups');
    System.assert(
      res.duplicatesSummary.contains('No likely duplicates'),
      'Expected no-duplicates message'
    );
  }

  @isTest
  static void unsupportedObjectReturnsError() {
    DQ_DuplicateScan.Request req = new DQ_DuplicateScan.Request();
    req.objectName = 'Lead';

    Test.startTest();
    List<DQ_DuplicateScan.Result> results = DQ_DuplicateScan.execute(
      new List<DQ_DuplicateScan.Request>{ req }
    );
    Test.stopTest();

    DQ_DuplicateScan.Result res = results[0];
    System.assertEquals(false, res.isSuccess, 'Expected failure');
    System.assert(
      res.errorMessage.contains('supports Account'),
      'Expected unsupported-object error'
    );
  }
}
