@isTest
private class FR_PipelineSnapshotTest {
  @isTest
  static void snapshotWithOpenPipeline() {
    Account acc = new Account(Name = 'Pipeline Test Co');
    insert acc;

    List<Opportunity> opps = new List<Opportunity>{
      new Opportunity(
        Name = 'Deal A',
        AccountId = acc.Id,
        StageName = 'Prospecting',
        Amount = 10000,
        Probability = 10,
        CloseDate = Date.today()
      ),
      new Opportunity(
        Name = 'Deal B',
        AccountId = acc.Id,
        StageName = 'Prospecting',
        Amount = 20000,
        Probability = 10,
        CloseDate = Date.today()
      ),
      new Opportunity(
        Name = 'Deal C',
        AccountId = acc.Id,
        StageName = 'Proposal/Price Quote',
        Amount = 50000,
        Probability = 75,
        CloseDate = Date.today()
      )
    };
    insert opps;

    FR_PipelineSnapshot.Request req = new FR_PipelineSnapshot.Request();
    req.period = 'this quarter';

    Test.startTest();
    List<FR_PipelineSnapshot.Result> results = FR_PipelineSnapshot.execute(
      new List<FR_PipelineSnapshot.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'One result expected');
    FR_PipelineSnapshot.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assertEquals(null, res.errorMessage, 'No error expected');
    System.assert(
      String.isNotBlank(res.snapshot),
      'Snapshot should not be blank'
    );
    System.assert(
      res.snapshot.contains('Prospecting'),
      'Snapshot should contain a stage name'
    );
    System.assert(
      res.snapshot.contains('Total'),
      'Snapshot should contain a total line'
    );
  }

  @isTest
  static void snapshotWithNoPipeline() {
    FR_PipelineSnapshot.Request req = new FR_PipelineSnapshot.Request();

    Test.startTest();
    List<FR_PipelineSnapshot.Result> results = FR_PipelineSnapshot.execute(
      new List<FR_PipelineSnapshot.Request>{ req }
    );
    Test.stopTest();

    System.assertEquals(1, results.size(), 'One result expected');
    FR_PipelineSnapshot.Result res = results[0];
    System.assertEquals(true, res.isSuccess, 'Expected success');
    System.assertEquals(
      true,
      res.snapshot.startsWith('No open pipeline for this quarter'),
      'Expected empty-pipeline message'
    );
  }
}
