@isTest
private class RN_HealthScoreTest {
  @isTest
  static void assessesExistingAccount() {
    Account acct = new Account(Name = 'Acme Renewals');
    insert acct;

    insert new List<Case>{
      new Case(AccountId = acct.Id, Status = 'New', Subject = 'Open issue'),
      new Case(AccountId = acct.Id, Status = 'Closed', Subject = 'Done issue')
    };

    insert new Task(
      WhatId = acct.Id,
      Subject = 'Check-in call',
      ActivityDate = System.today()
    );

    RN_HealthScore.Request req = new RN_HealthScore.Request();
    req.accountId = acct.Id;

    Test.startTest();
    List<RN_HealthScore.Result> results = RN_HealthScore.execute(
      new List<RN_HealthScore.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'One result expected');
    RN_HealthScore.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Assessment should succeed');
    System.assertEquals(acct.Id, res.accountId, 'Account Id should echo');
    System.assert(
      String.isNotBlank(res.healthSummary),
      'Health summary should not be blank'
    );
  }

  @isTest
  static void returnsNotFoundForMissingAccount() {
    Account acct = new Account(Name = 'Temp Account');
    insert acct;
    Id deletedId = acct.Id;
    delete acct;

    RN_HealthScore.Request req = new RN_HealthScore.Request();
    req.accountId = deletedId;

    Test.startTest();
    List<RN_HealthScore.Result> results = RN_HealthScore.execute(
      new List<RN_HealthScore.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'One result expected');
    RN_HealthScore.Result res = results[0];
    System.assertEquals(false, res.isSuccess, 'Missing account should fail');
    System.assertEquals(deletedId, res.accountId, 'Account Id should echo');
    System.assert(
      res.errorMessage != null &&
      res.errorMessage.contains('Account not found'),
      'Error message should indicate not found'
    );
  }
}
