@isTest
private class OS_ReadOppContextTest {
  @isTest
  static void returnsContextForExistingOpp() {
    Account acct = new Account(Name = 'Acme Corp', Industry = 'Technology');
    insert acct;

    Opportunity opp = new Opportunity(
      Name = 'Acme Platform Deal',
      StageName = 'Prospecting',
      CloseDate = Date.today().addDays(30),
      Amount = 50000,
      Type = 'New Business',
      Description = 'Strategic platform expansion opportunity.',
      AccountId = acct.Id
    );
    insert opp;

    Contact con = new Contact(
      FirstName = 'Jane',
      LastName = 'Buyer',
      AccountId = acct.Id
    );
    insert con;

    insert new OpportunityContactRole(
      OpportunityId = opp.Id,
      ContactId = con.Id,
      Role = 'Decision Maker',
      IsPrimary = true
    );

    insert new Task(
      WhatId = opp.Id,
      Subject = 'Discovery call',
      Status = 'Completed',
      ActivityDate = Date.today()
    );

    OS_ReadOppContext.Request req = new OS_ReadOppContext.Request();
    req.opportunityId = opp.Id;

    Test.startTest();
    List<OS_ReadOppContext.Result> results = OS_ReadOppContext.execute(
      new List<OS_ReadOppContext.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'Expected one result');
    OS_ReadOppContext.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assertEquals(opp.Id, res.opportunityId, 'Id should be echoed');
    System.assert(
      String.isNotBlank(res.context),
      'Context should not be blank'
    );
    System.assert(
      res.context.contains('Acme Platform Deal'),
      'Context should contain the Opportunity name'
    );
    System.assert(
      res.context.contains('Jane Buyer'),
      'Context should contain the stakeholder'
    );
  }

  @isTest
  static void returnsFailureWhenOppNotFound() {
    Opportunity opp = new Opportunity(
      Name = 'Temp Deal',
      StageName = 'Prospecting',
      CloseDate = Date.today().addDays(15)
    );
    insert opp;
    Id deletedId = opp.Id;
    delete opp;

    OS_ReadOppContext.Request req = new OS_ReadOppContext.Request();
    req.opportunityId = deletedId;

    Test.startTest();
    List<OS_ReadOppContext.Result> results = OS_ReadOppContext.execute(
      new List<OS_ReadOppContext.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'Expected one result');
    OS_ReadOppContext.Result res = results[0];
    System.assertEquals(false, res.isSuccess, 'Expected failure');
    System.assertEquals(deletedId, res.opportunityId, 'Id should be echoed');
    System.assert(
      res.errorMessage != null && res.errorMessage.contains('not found'),
      'Expected not-found error message'
    );
  }
}
