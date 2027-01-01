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

    Assert.areEqual(1, results.size(), 'One result expected');
    DQ_DuplicateScan.Result res = results[0];
    Assert.areEqual(true, res.isSuccess, 'Expected success');
    Assert.areEqual('1', res.matchCount, 'Expected one duplicate group');
    Assert.isTrue(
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
    Assert.areEqual(true, res.isSuccess, 'Expected success');
    Assert.isTrue(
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
    Assert.areEqual(true, res.isSuccess, 'Expected success');
    Assert.areEqual('1', res.matchCount, 'Expected one duplicate group');
    Assert.isTrue(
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
    Assert.areEqual(true, res.isSuccess, 'Expected success');
    Assert.areEqual('0', res.matchCount, 'Expected zero groups');
    Assert.isTrue(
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
    Assert.areEqual(false, res.isSuccess, 'Expected failure');
    Assert.isTrue(
      res.errorMessage.contains('supports Account'),
      'Expected unsupported-object error'
    );
  }
}
