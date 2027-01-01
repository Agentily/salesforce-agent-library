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

    Assert.areEqual(1, results.size(), 'One result expected');
    FR_PipelineSnapshot.Result res = results[0];
    Assert.areEqual(true, res.isSuccess, 'Expected success');
    Assert.areEqual(null, res.errorMessage, 'No error expected');
    Assert.isTrue(
      String.isNotBlank(res.snapshot),
      'Snapshot should not be blank'
    );
    Assert.isTrue(
      res.snapshot.contains('Prospecting'),
      'Snapshot should contain a stage name'
    );
    Assert.isTrue(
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

    Assert.areEqual(1, results.size(), 'One result expected');
    FR_PipelineSnapshot.Result res = results[0];
    Assert.areEqual(true, res.isSuccess, 'Expected success');
    Assert.areEqual(
      true,
      res.snapshot.startsWith('No open pipeline for this quarter'),
      'Expected empty-pipeline message'
    );
  }
}
