@isTest
private class OS_SimilarDealsTest {
  @testSetup
  static void setup() {
    Account acct = new Account(Name = 'Acme Corp', Industry = 'Technology');
    insert acct;

    // Target open opportunity with an Amount.
    Opportunity target = new Opportunity(
      Name = 'Target Deal',
      AccountId = acct.Id,
      Amount = 100000,
      Type = 'New Business',
      StageName = 'Prospecting',
      CloseDate = Date.today().addDays(30)
    );
    insert target;

    // Comparable ClosedWon deals: same Industry (via Account) and similar Amount.
    List<Opportunity> won = new List<Opportunity>{
      new Opportunity(
        Name = 'Won Deal A',
        AccountId = acct.Id,
        Amount = 90000,
        StageName = 'Closed Won',
        CloseDate = Date.today().addDays(-10)
      ),
      new Opportunity(
        Name = 'Won Deal B',
        AccountId = acct.Id,
        Amount = 110000,
        StageName = 'Closed Won',
        CloseDate = Date.today().addDays(-20)
      ),
      new Opportunity(
        Name = 'Won Deal C',
        AccountId = acct.Id,
        Amount = 120000,
        StageName = 'Closed Won',
        CloseDate = Date.today().addDays(-30)
      )
    };
    insert won;
  }

  @isTest
  static void testFindSimilarDealsSuccess() {
    Opportunity target = [
      SELECT Id
      FROM Opportunity
      WHERE Name = 'Target Deal'
      LIMIT 1
    ];
    OS_SimilarDeals.Request req = new OS_SimilarDeals.Request();
    req.opportunityId = target.Id;

    Test.startTest();
    List<OS_SimilarDeals.Result> results = OS_SimilarDeals.execute(
      new List<OS_SimilarDeals.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'One result expected');
    OS_SimilarDeals.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Should succeed');
    System.assertNotEquals('0', res.matchCount, 'Should find matches');
    System.assert(
      String.isNotBlank(res.similarDealsSummary),
      'Summary should not be blank'
    );
    System.assertEquals(null, res.errorMessage, 'No error expected');
  }

  @isTest
  static void testNotFound() {
    // Insert then delete an Opportunity to obtain a valid-but-missing Id.
    Account acct = new Account(Name = 'Temp', Industry = 'Finance');
    insert acct;
    Opportunity temp = new Opportunity(
      Name = 'Temp Deal',
      AccountId = acct.Id,
      Amount = 5000,
      StageName = 'Prospecting',
      CloseDate = Date.today().addDays(15)
    );
    insert temp;
    Id missingId = temp.Id;
    delete temp;

    OS_SimilarDeals.Request req = new OS_SimilarDeals.Request();
    req.opportunityId = missingId;

    Test.startTest();
    List<OS_SimilarDeals.Result> results = OS_SimilarDeals.execute(
      new List<OS_SimilarDeals.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'One result expected');
    OS_SimilarDeals.Result res = results[0];
    System.assertEquals(false, res.isSuccess, 'Should not succeed');
    System.assert(
      String.isNotBlank(res.errorMessage),
      'Error message expected'
    );
    System.assertEquals('0', res.matchCount, 'No matches when not found');
  }

  @isTest
  static void testInvalidIdHitsCatch() {
    OS_SimilarDeals.Request req = new OS_SimilarDeals.Request();
    req.opportunityId = 'not-a-valid-id';

    Test.startTest();
    List<OS_SimilarDeals.Result> results = OS_SimilarDeals.execute(
      new List<OS_SimilarDeals.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(false, results[0].isSuccess, 'Invalid id should fail');
    System.assert(
      String.isNotBlank(results[0].errorMessage),
      'Error message expected'
    );
  }

  @isTest
  static void testNoAmountNoIndustryFallback() {
    // Account without Industry and Opportunity without Amount → fallback path.
    Account acct = new Account(Name = 'Bare Co');
    insert acct;
    Opportunity target = new Opportunity(
      Name = 'Bare Target',
      AccountId = acct.Id,
      StageName = 'Prospecting',
      CloseDate = Date.today().addDays(30)
    );
    insert target;
    // A won deal so the fallback query returns something.
    Opportunity won = new Opportunity(
      Name = 'Bare Won',
      AccountId = acct.Id,
      Amount = 4000,
      StageName = 'Closed Won',
      CloseDate = Date.today().addDays(-5)
    );
    insert won;

    OS_SimilarDeals.Request req = new OS_SimilarDeals.Request();
    req.opportunityId = target.Id;

    Test.startTest();
    List<OS_SimilarDeals.Result> results = OS_SimilarDeals.execute(
      new List<OS_SimilarDeals.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(true, results[0].isSuccess, 'Fallback should succeed');
    System.assert(
      String.isNotBlank(results[0].similarDealsSummary),
      'Summary should not be blank'
    );
  }
}
