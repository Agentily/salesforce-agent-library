@isTest
private class EB_RecentCasesTest {
  @isTest
  static void summarizesCasesWithOpenAndEscalated() {
    Account acct = new Account(Name = 'Wayne Enterprises');
    insert acct;

    List<Case> cases = new List<Case>{
      new Case(
        Subject = 'Login failure',
        Status = 'New',
        Priority = 'High',
        AccountId = acct.Id
      ),
      new Case(
        Subject = 'Billing question',
        Status = 'Working',
        Priority = 'Medium',
        IsEscalated = true,
        AccountId = acct.Id
      ),
      new Case(
        Subject = 'Resolved ticket',
        Status = 'Closed',
        Priority = 'Low',
        AccountId = acct.Id
      )
    };
    insert cases;

    EB_RecentCases.Request req = new EB_RecentCases.Request();
    req.accountId = acct.Id;

    Test.startTest();
    List<EB_RecentCases.Result> results = EB_RecentCases.execute(
      new List<EB_RecentCases.Request>{ req }
    );
    Test.stopTest();

    EB_RecentCases.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assert(
      res.casesSummary.contains('Wayne Enterprises'),
      'Summary should contain the Account name'
    );
    System.assert(
      res.casesSummary.contains('Login failure'),
      'Summary should list a recent case'
    );
    System.assert(
      res.casesSummary.contains('Escalated: 1'),
      'Summary should report one escalated case'
    );
  }

  @isTest
  static void handlesAccountWithNoCases() {
    Account acct = new Account(Name = 'Quiet Co');
    insert acct;

    EB_RecentCases.Request req = new EB_RecentCases.Request();
    req.accountId = acct.Id;

    Test.startTest();
    List<EB_RecentCases.Result> results = EB_RecentCases.execute(
      new List<EB_RecentCases.Request>{ req }
    );
    Test.stopTest();

    EB_RecentCases.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assert(
      res.casesSummary.contains('none on record'),
      'Summary should note no cases'
    );
  }

  @isTest
  static void returnsFailureWhenAccountNotFound() {
    Account acct = new Account(Name = 'Temp Account');
    insert acct;
    Id deletedId = acct.Id;
    delete acct;

    EB_RecentCases.Request req = new EB_RecentCases.Request();
    req.accountId = deletedId;

    Test.startTest();
    List<EB_RecentCases.Result> results = EB_RecentCases.execute(
      new List<EB_RecentCases.Request>{ req }
    );
    Test.stopTest();

    EB_RecentCases.Result res = results[0];
    System.assertEquals(false, res.isSuccess, 'Expected failure');
    System.assert(
      res.errorMessage != null && res.errorMessage.contains('not found'),
      'Expected not-found error message'
    );
  }

  @isTest
  static void returnsFailureWhenBlankId() {
    EB_RecentCases.Request req = new EB_RecentCases.Request();
    req.accountId = null;

    Test.startTest();
    List<EB_RecentCases.Result> results = EB_RecentCases.execute(
      new List<EB_RecentCases.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(false, results[0].isSuccess, 'Expected failure');
  }
}
