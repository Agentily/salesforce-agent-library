@isTest
private class FR_StageDeltasTest {
  @isTest
  static void returnsClosedDealSummary() {
    Account acc = new Account(Name = 'FR Delta Co');
    insert acc;

    List<Opportunity> opps = new List<Opportunity>{
      new Opportunity(
        Name = 'Won Deal',
        AccountId = acc.Id,
        StageName = 'Closed Won',
        CloseDate = Date.today(),
        Amount = 10000
      ),
      new Opportunity(
        Name = 'Open Deal',
        AccountId = acc.Id,
        StageName = 'Prospecting',
        CloseDate = Date.today().addDays(30),
        Amount = 5000
      )
    };
    insert opps;

    FR_StageDeltas.Request req = new FR_StageDeltas.Request();
    req.period = 'THIS_QUARTER';

    Test.startTest();
    List<FR_StageDeltas.Result> results = FR_StageDeltas.execute(
      new List<FR_StageDeltas.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'Expected one result');
    FR_StageDeltas.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Should succeed');
    System.assertNotEquals(null, res.deltas, 'deltas should not be null');
    System.assert(
      res.deltas.contains('Closed Won'),
      'deltas should include closed-deal summary: ' + res.deltas
    );
  }

  @isTest
  static void handlesNoMovementGracefully() {
    // No closed deals this quarter, no field history in a test transaction.
    Account acc = new Account(Name = 'FR Empty Co');
    insert acc;
    insert new Opportunity(
      Name = 'Future Deal',
      AccountId = acc.Id,
      StageName = 'Prospecting',
      CloseDate = Date.today().addDays(400),
      Amount = 1000
    );

    Test.startTest();
    List<FR_StageDeltas.Result> results = FR_StageDeltas.execute(
      new List<FR_StageDeltas.Request>{ new FR_StageDeltas.Request() }
    );
    Test.stopTest();

    FR_StageDeltas.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Should succeed');
    System.assertNotEquals(null, res.deltas, 'deltas should not be null');
  }

  @isTest
  static void countsFieldHistoryInPeriod() {
    Opportunity opp = new Opportunity(
      Name = 'Moved Deal',
      StageName = 'Prospecting',
      CloseDate = Date.today()
    );
    insert opp;
    insert new List<OpportunityFieldHistory>{
      new OpportunityFieldHistory(OpportunityId = opp.Id, Field = 'StageName'),
      new OpportunityFieldHistory(OpportunityId = opp.Id, Field = 'Amount'),
      new OpportunityFieldHistory(OpportunityId = opp.Id, Field = 'CloseDate')
    };
    FR_StageDeltas.Request req = new FR_StageDeltas.Request();
    req.period = 'this month';
    FR_StageDeltas.Result res = FR_StageDeltas.execute(
      new List<FR_StageDeltas.Request>{ req }
    )[0];
    Assert.isTrue(res.isSuccess, 'Should succeed');
    Assert.isTrue(res.deltas.contains('1 stage changes'), res.deltas);
    Assert.isTrue(res.deltas.contains('1 amount changes'), res.deltas);
  }
}
