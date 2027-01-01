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
    Assert.areEqual(true, res.isSuccess, 'Expected success');
    Assert.isTrue(
      res.casesSummary.contains('Wayne Enterprises'),
      'Summary should contain the Account name'
    );
    Assert.isTrue(
      res.casesSummary.contains('Login failure'),
      'Summary should list a recent case'
    );
    Assert.isTrue(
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
    Assert.areEqual(true, res.isSuccess, 'Expected success');
    Assert.isTrue(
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
    Assert.areEqual(false, res.isSuccess, 'Expected failure');
    Assert.isTrue(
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

    Assert.areEqual(false, results[0].isSuccess, 'Expected failure');
  }

  @isTest
  static void shouldReturnSafeMessage_WhenUserHasNoAccess() {
    Account acct = new Account(Name = 'Private Account');
    insert acct;
    Profile chatterFree = [
      SELECT Id
      FROM Profile
      WHERE Name = 'Chatter Free User'
      LIMIT 1
    ];
    String unique = 'eb' + Datetime.now().getTime() + '@example.com';
    User noAccess = new User(
      ProfileId = chatterFree.Id,
      LastName = 'NoAccess',
      Alias = 'ebnoacc',
      Email = unique,
      Username = unique,
      TimeZoneSidKey = 'GMT',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US'
    );
    EB_RecentCases.Request request = new EB_RecentCases.Request();
    request.accountId = acct.Id;

    System.runAs(noAccess) {
      EB_RecentCases.Result result = EB_RecentCases.execute(
        new List<EB_RecentCases.Request>{ request }
      )[0];

      Assert.areEqual(false, result.isSuccess, 'No access means no summary');
      Assert.areEqual(
        'Something went wrong. You may not have access to this data.',
        result.errorMessage,
        'No system details should be shown'
      );
    }
  }
}
