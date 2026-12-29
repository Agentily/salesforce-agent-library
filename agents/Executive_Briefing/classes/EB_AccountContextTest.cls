@isTest
private class EB_AccountContextTest {
  @isTest
  static void returnsSummaryForExistingAccount() {
    Account acct = new Account(
      Name = 'Globex Corp',
      Industry = 'Technology',
      Type = 'Customer - Direct'
    );
    insert acct;

    Opportunity opp = new Opportunity(
      Name = 'Globex Platform Deal',
      StageName = 'Prospecting',
      CloseDate = Date.today().addDays(30),
      Amount = 75000,
      AccountId = acct.Id
    );
    insert opp;

    Contact con = new Contact(
      FirstName = 'Alice',
      LastName = 'Executive',
      AccountId = acct.Id
    );
    insert con;

    insert new OpportunityContactRole(
      OpportunityId = opp.Id,
      ContactId = con.Id,
      Role = 'Economic Buyer',
      IsPrimary = true
    );

    EB_AccountContext.Request req = new EB_AccountContext.Request();
    req.accountId = acct.Id;

    Test.startTest();
    List<EB_AccountContext.Result> results = EB_AccountContext.execute(
      new List<EB_AccountContext.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'Expected one result');
    EB_AccountContext.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assertEquals(acct.Id, res.accountId, 'Id should be echoed');
    System.assert(
      String.isNotBlank(res.accountSummary),
      'Summary should not be blank'
    );
    System.assert(
      res.accountSummary.contains('Globex Corp'),
      'Summary should contain the Account name'
    );
    System.assert(
      res.accountSummary.contains('Alice Executive'),
      'Summary should contain the primary contact'
    );
  }

  @isTest
  static void fallsBackToContactsWhenNoRoles() {
    Account acct = new Account(Name = 'Initech', Industry = 'Manufacturing');
    insert acct;

    insert new Contact(
      FirstName = 'Bob',
      LastName = 'Manager',
      Title = 'VP Ops',
      AccountId = acct.Id
    );

    EB_AccountContext.Request req = new EB_AccountContext.Request();
    req.accountId = acct.Id;

    Test.startTest();
    List<EB_AccountContext.Result> results = EB_AccountContext.execute(
      new List<EB_AccountContext.Request>{ req }
    );
    Test.stopTest();

    EB_AccountContext.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assert(
      res.accountSummary.contains('Bob Manager'),
      'Summary should include a related Contact when no roles exist'
    );
  }

  @isTest
  static void returnsFailureWhenAccountNotFound() {
    Account acct = new Account(Name = 'Temp Account');
    insert acct;
    Id deletedId = acct.Id;
    delete acct;

    EB_AccountContext.Request req = new EB_AccountContext.Request();
    req.accountId = deletedId;

    Test.startTest();
    List<EB_AccountContext.Result> results = EB_AccountContext.execute(
      new List<EB_AccountContext.Request>{ req }
    );
    Test.stopTest();

    EB_AccountContext.Result res = results[0];
    System.assertEquals(false, res.isSuccess, 'Expected failure');
    System.assertEquals(deletedId, res.accountId, 'Id should be echoed');
    System.assert(
      res.errorMessage != null && res.errorMessage.contains('not found'),
      'Expected not-found error message'
    );
  }
}
