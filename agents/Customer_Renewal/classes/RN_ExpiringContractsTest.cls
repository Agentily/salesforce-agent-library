@isTest
private class RN_ExpiringContractsTest {
  @isTest
  static void testFindExpiringContracts() {
    Account acct = new Account(Name = 'Renewal Test Account');
    insert acct;

    // StartDate 11 months ago + 12 month term => EndDate ~1 month out.
    Contract c = new Contract(
      AccountId = acct.Id,
      StartDate = Date.today().addMonths(-11),
      ContractTerm = 12,
      Status = 'Draft'
    );
    insert c;

    // Requery to confirm the auto-derived EndDate.
    Contract requeried = [
      SELECT Id, EndDate, ContractNumber
      FROM Contract
      WHERE Id = :c.Id
    ];
    System.assertNotEquals(
      null,
      requeried.EndDate,
      'EndDate should be auto-derived'
    );

    RN_ExpiringContracts.Request req = new RN_ExpiringContracts.Request();
    req.daysAhead = '90';

    Test.startTest();
    List<RN_ExpiringContracts.Result> results = RN_ExpiringContracts.execute(
      new List<RN_ExpiringContracts.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'One result expected');
    RN_ExpiringContracts.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Should succeed');
    System.assert(
      String.isNotBlank(res.contractsSummary),
      'Summary should not be blank'
    );
    System.assert(res.matchCount.isNumeric(), 'matchCount should be numeric');
  }

  @isTest
  static void testBlankDaysDefaults() {
    RN_ExpiringContracts.Request req = new RN_ExpiringContracts.Request();
    req.daysAhead = null;

    Test.startTest();
    List<RN_ExpiringContracts.Result> results = RN_ExpiringContracts.execute(
      new List<RN_ExpiringContracts.Request>{ req }
    );
    Test.stopTest();

    RN_ExpiringContracts.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Should succeed with default');
    System.assert(res.matchCount.isNumeric(), 'matchCount should be numeric');
    System.assert(
      String.isNotBlank(res.contractsSummary),
      'Summary should not be blank'
    );
  }

  @isTest
  static void testInvalidDaysDefaults() {
    RN_ExpiringContracts.Request req = new RN_ExpiringContracts.Request();
    req.daysAhead = 'not-a-number';

    Test.startTest();
    List<RN_ExpiringContracts.Result> results = RN_ExpiringContracts.execute(
      new List<RN_ExpiringContracts.Request>{ req }
    );
    Test.stopTest();

    RN_ExpiringContracts.Result res = results[0];
    System.assertEquals(
      true,
      res.isSuccess,
      'Should succeed and fall back to default'
    );
    System.assert(res.matchCount.isNumeric(), 'matchCount should be numeric');
  }
}
