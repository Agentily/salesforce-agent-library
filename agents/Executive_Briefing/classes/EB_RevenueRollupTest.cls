@isTest
private class EB_RevenueRollupTest {
  @isTest
  static void summarizesPipelineWonAndLost() {
    Account acct = new Account(Name = 'Umbrella Inc');
    insert acct;

    List<Opportunity> opps = new List<Opportunity>{
      new Opportunity(
        Name = 'Big Open Deal',
        StageName = 'Negotiation/Review',
        Amount = 200000,
        CloseDate = Date.today().addDays(45),
        AccountId = acct.Id
      ),
      new Opportunity(
        Name = 'Small Open Deal',
        StageName = 'Prospecting',
        Amount = 15000,
        CloseDate = Date.today().addDays(60),
        AccountId = acct.Id
      ),
      new Opportunity(
        Name = 'Won Deal',
        StageName = 'Closed Won',
        Amount = 90000,
        CloseDate = Date.today(),
        AccountId = acct.Id
      ),
      new Opportunity(
        Name = 'Lost Deal',
        StageName = 'Closed Lost',
        Amount = 30000,
        CloseDate = Date.today().addDays(-10),
        AccountId = acct.Id
      )
    };
    insert opps;

    EB_RevenueRollup.Request req = new EB_RevenueRollup.Request();
    req.accountId = acct.Id;

    Test.startTest();
    List<EB_RevenueRollup.Result> results = EB_RevenueRollup.execute(
      new List<EB_RevenueRollup.Request>{ req }
    );
    Test.stopTest();

    EB_RevenueRollup.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assert(
      res.revenueSummary.contains('Umbrella Inc'),
      'Summary should contain the Account name'
    );
    System.assert(
      res.revenueSummary.contains('Big Open Deal'),
      'Largest open opp should be listed'
    );
    System.assert(
      res.revenueSummary.contains('Won this year'),
      'Summary should mention won-this-year'
    );
    System.assert(
      res.revenueSummary.contains('Lost opportunities: 1'),
      'Summary should report one lost opportunity'
    );
  }

  @isTest
  static void handlesAccountWithNoOpportunities() {
    Account acct = new Account(Name = 'Empty Co');
    insert acct;

    EB_RevenueRollup.Request req = new EB_RevenueRollup.Request();
    req.accountId = acct.Id;

    Test.startTest();
    List<EB_RevenueRollup.Result> results = EB_RevenueRollup.execute(
      new List<EB_RevenueRollup.Request>{ req }
    );
    Test.stopTest();

    EB_RevenueRollup.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assert(
      res.revenueSummary.contains('none on record'),
      'Summary should note no open opps'
    );
  }

  @isTest
  static void returnsFailureWhenAccountNotFound() {
    Account acct = new Account(Name = 'Temp Account');
    insert acct;
    Id deletedId = acct.Id;
    delete acct;

    EB_RevenueRollup.Request req = new EB_RevenueRollup.Request();
    req.accountId = deletedId;

    Test.startTest();
    List<EB_RevenueRollup.Result> results = EB_RevenueRollup.execute(
      new List<EB_RevenueRollup.Request>{ req }
    );
    Test.stopTest();

    EB_RevenueRollup.Result res = results[0];
    System.assertEquals(false, res.isSuccess, 'Expected failure');
    System.assert(
      res.errorMessage != null && res.errorMessage.contains('not found'),
      'Expected not-found error message'
    );
  }

  @isTest
  static void returnsFailureWhenBlankId() {
    EB_RevenueRollup.Request req = new EB_RevenueRollup.Request();
    req.accountId = '';

    Test.startTest();
    List<EB_RevenueRollup.Result> results = EB_RevenueRollup.execute(
      new List<EB_RevenueRollup.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(false, results[0].isSuccess, 'Expected failure');
  }
}
