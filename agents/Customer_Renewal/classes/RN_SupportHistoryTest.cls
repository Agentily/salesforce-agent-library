@isTest
private class RN_SupportHistoryTest {
  @isTest
  static void returnsSummaryForAccountWithCases() {
    Account acct = new Account(Name = 'Support History Acct');
    insert acct;
    List<Case> cases = new List<Case>{
      new Case(
        AccountId = acct.Id,
        Subject = 'Login issue',
        Status = 'New',
        Priority = 'High',
        IsEscalated = true
      ),
      new Case(
        AccountId = acct.Id,
        Subject = 'General question',
        Status = 'Closed',
        Priority = 'Low',
        IsEscalated = false
      )
    };
    insert cases;

    RN_SupportHistory.Request req = new RN_SupportHistory.Request();
    req.accountId = acct.Id;

    Test.startTest();
    List<RN_SupportHistory.Result> results = RN_SupportHistory.execute(
      new List<RN_SupportHistory.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'One result expected');
    RN_SupportHistory.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Should succeed');
    System.assert(
      String.isNotBlank(res.supportSummary),
      'Summary should not be blank'
    );
    System.assert(
      res.supportSummary.contains('Login issue'),
      'Summary should contain a case subject'
    );
    System.assert(
      res.supportSummary.contains('Escalated'),
      'Summary should flag the escalated case'
    );
  }

  @isTest
  static void returnsMessageForAccountWithNoCases() {
    Account acct = new Account(Name = 'Empty Acct');
    insert acct;

    RN_SupportHistory.Request req = new RN_SupportHistory.Request();
    req.accountId = acct.Id;

    Test.startTest();
    List<RN_SupportHistory.Result> results = RN_SupportHistory.execute(
      new List<RN_SupportHistory.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'One result expected');
    RN_SupportHistory.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Should succeed');
    System.assertEquals(
      'No recent support cases for this account.',
      res.supportSummary,
      'Empty-account message expected'
    );
  }

  @isTest
  static void missingAccountIsReported() {
    Account acct = new Account(Name = 'Deleted Acct');
    insert acct;
    delete acct;
    RN_SupportHistory.Request req = new RN_SupportHistory.Request();
    req.accountId = acct.Id;
    RN_SupportHistory.Result res = RN_SupportHistory.execute(
      new List<RN_SupportHistory.Request>{ req }
    )[0];
    System.assertEquals(false, res.isSuccess);
    System.assert(res.errorMessage.contains('Account not found'));
  }
}
