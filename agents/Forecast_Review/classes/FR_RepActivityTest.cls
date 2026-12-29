@isTest
private class FR_RepActivityTest {
  @isTest
  static void rollsUpOpenOppActivity() {
    Account acct = new Account(Name = 'FR Test Account');
    insert acct;

    Opportunity opp = new Opportunity(
      Name = 'FR Test Opp',
      StageName = 'Prospecting',
      CloseDate = Date.today(),
      AccountId = acct.Id,
      OwnerId = UserInfo.getUserId()
    );
    insert opp;

    Task t = new Task(
      Subject = 'FR Test Call',
      WhatId = opp.Id,
      Status = 'Completed'
    );
    insert t;

    FR_RepActivity.Request req = new FR_RepActivity.Request();
    req.period = 'THIS_QUARTER';

    Test.startTest();
    List<FR_RepActivity.Result> results = FR_RepActivity.execute(
      new List<FR_RepActivity.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'Expected one result');
    FR_RepActivity.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assert(
      String.isNotBlank(res.activitySummary),
      'Expected a non-blank activity summary'
    );
  }

  @isTest
  static void handlesNoOpenOpps() {
    FR_RepActivity.Request req = new FR_RepActivity.Request();

    Test.startTest();
    List<FR_RepActivity.Result> results = FR_RepActivity.execute(
      new List<FR_RepActivity.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(true, results[0].isSuccess, 'Expected success');
    System.assertEquals(
      'No open opportunities this period.',
      results[0].activitySummary,
      'Expected empty-period message'
    );
  }
}
