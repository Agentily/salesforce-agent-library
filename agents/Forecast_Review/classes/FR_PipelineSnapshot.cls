/** Backs Agentforce action pipeline_snapshot — target: "apex://FR_PipelineSnapshot" */
public with sharing class FR_PipelineSnapshot {
  public class Request {
    @InvocableVariable(
      label='Period'
      description='this/last/next + month, quarter or year. Defaults to this quarter'
      required=false
    )
    public String period;
  }
  public class Result {
    @InvocableVariable(
      label='Snapshot'
      description='Open pipeline grouped by stage'
    )
    public String snapshot;
    @InvocableVariable(
      label='Is Success'
      description='Whether the operation succeeded'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if it failed'
    )
    public String errorMessage;
  }
  /**
   * Snapshot the open pipeline grouped by stage.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Pipeline Snapshot'
    description='Snapshot the open pipeline grouped by stage'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      out.add(buildSnapshot(FR_Period.resolve(req.period)));
    }
    return out;
  }

  private static Result buildSnapshot(FR_Period period) {
    Result res = new Result();
    try {
      List<Opportunity> opps = [
        SELECT StageName, Amount, Probability
        FROM Opportunity
        WHERE
          IsClosed = FALSE
          AND CloseDate >= :period.startDate
          AND CloseDate <= :period.endDate
        WITH USER_MODE
      ];
      if (opps.isEmpty()) {
        res.snapshot = 'No open pipeline for ' + period.periodName + '.';
        res.isSuccess = true;
        return res;
      }

      Map<String, Integer> countByStage = new Map<String, Integer>();
      Map<String, Decimal> totalByStage = new Map<String, Decimal>();
      Map<String, Decimal> weightedByStage = new Map<String, Decimal>();
      Integer totalDeals = 0;
      Decimal grandTotal = 0;
      Decimal grandWeighted = 0;

      for (Opportunity opp : opps) {
        String stage = opp.StageName;
        Decimal amt = opp.Amount == null ? 0 : opp.Amount;
        Decimal prob = opp.Probability == null ? 0 : opp.Probability;
        Decimal weighted = amt * prob / 100;

        Integer c = countByStage.containsKey(stage)
          ? countByStage.get(stage)
          : 0;
        countByStage.put(stage, c + 1);

        Decimal t = totalByStage.containsKey(stage)
          ? totalByStage.get(stage)
          : 0;
        totalByStage.put(stage, t + amt);

        Decimal w = weightedByStage.containsKey(stage)
          ? weightedByStage.get(stage)
          : 0;
        weightedByStage.put(stage, w + weighted);

        totalDeals++;
        grandTotal += amt;
        grandWeighted += weighted;
      }

      List<String> lines = new List<String>{ 'Period: ' + period.periodName };
      for (String stage : countByStage.keySet()) {
        lines.add(
          stage +
            ' — ' +
            countByStage.get(stage) +
            ' deals — ' +
            totalByStage.get(stage).setScale(0) +
            ' (weighted ' +
            weightedByStage.get(stage).setScale(0) +
            ')'
        );
      }
      lines.add(
        'Total — ' +
          totalDeals +
          ' deals — ' +
          grandTotal.setScale(0) +
          ' (weighted ' +
          grandWeighted.setScale(0) +
          ')'
      );

      res.snapshot = String.join(lines, '\n');
      res.isSuccess = true;
    } catch (Exception e) {
      res.isSuccess = false;
      res.errorMessage = safeMessage(e);
    }
    return res;
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    return 'Something went wrong. You may not have access to this data.';
  }
}
