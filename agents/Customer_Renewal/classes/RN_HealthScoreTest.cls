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

    Assert.areEqual(1, results.size(), 'One result expected');
    RN_HealthScore.Result res = results[0];
    Assert.areEqual(true, res.isSuccess, 'Assessment should succeed');
    Assert.areEqual(acct.Id, res.accountId, 'Account Id should echo');
    Assert.isTrue(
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

    Assert.areEqual(1, results.size(), 'One result expected');
    RN_HealthScore.Result res = results[0];
    Assert.areEqual(false, res.isSuccess, 'Missing account should fail');
    Assert.areEqual(deletedId, res.accountId, 'Account Id should echo');
    Assert.isTrue(
      res.errorMessage != null &&
      res.errorMessage.contains('Account not found'),
      'Error message should indicate not found'
    );
  }
}
