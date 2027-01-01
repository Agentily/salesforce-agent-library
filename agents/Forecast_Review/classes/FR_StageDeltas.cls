/** Backs Forecast_Review action stage_deltas — target: "apex://FR_StageDeltas" */
public with sharing class FR_StageDeltas {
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
      label='Deltas'
      description='Period-over-period stage/amount movement'
    )
    public String deltas;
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
   * Period-over-period stage and amount movement.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Stage Deltas'
    description='Period-over-period stage and amount movement'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      out.add(computeDeltas(FR_Period.resolve(req.period)));
    }
    return out;
  }

  private static Result computeDeltas(FR_Period period) {
    Datetime fromTime = Datetime.newInstance(
      period.startDate,
      Time.newInstance(0, 0, 0, 0)
    );
    Datetime toTime = Datetime.newInstance(
      period.endDate.addDays(1),
      Time.newInstance(0, 0, 0, 0)
    );
    Boolean historyAvailable = true;
    Integer pushedOut = 0;
    Result res = new Result();
    res.isSuccess = true;
    try {
      Integer stageChanges = 0;
      Integer amountChanges = 0;
      Integer closeDateChanges = 0;
      List<String> examples = new List<String>();

      // Field-history tracking may be disabled in a dev org, or the object may
      // not be queryable. Isolate so we still return the closed-deal summary.
      try {
        List<OpportunityFieldHistory> history = [
          SELECT OpportunityId, Field, OldValue, NewValue, CreatedDate
          FROM OpportunityFieldHistory
          WHERE
            Field IN ('StageName', 'Amount', 'CloseDate')
            AND CreatedDate >= :fromTime
            AND CreatedDate < :toTime
          WITH USER_MODE
          ORDER BY CreatedDate DESC
          LIMIT 200
        ];
        for (OpportunityFieldHistory h : history) {
          if (h.Field == 'StageName') {
            stageChanges++;
            if (examples.size() < 5) {
              examples.add(
                'Opp ' +
                  h.OpportunityId +
                  ': stage ' +
                  String.valueOf(h.OldValue) +
                  ' -> ' +
                  String.valueOf(h.NewValue)
              );
            }
          } else if (h.Field == 'Amount') {
            amountChanges++;
          } else if (h.Field == 'CloseDate') {
            closeDateChanges++;
            if (
              h.OldValue instanceof Date &&
              h.NewValue instanceof Date &&
              (Date) h.NewValue > (Date) h.OldValue
            ) {
              pushedOut++;
            }
          }
        }
      } catch (Exception histEx) {
        // Continue with closed deals, but tell the user history is missing.
        historyAvailable = false;
      }

      // Closed deals this quarter (independent of field-history availability).
      Integer wonCount = 0;
      Integer lostCount = 0;
      Decimal wonAmount = 0;
      Decimal lostAmount = 0;
      for (Opportunity o : [
        SELECT Id, Name, StageName, Amount, IsWon
        FROM Opportunity
        WHERE
          IsClosed = TRUE
          AND CloseDate >= :period.startDate
          AND CloseDate <= :period.endDate
        WITH USER_MODE
        LIMIT 200
      ]) {
        if (o.IsWon) {
          wonCount++;
          if (o.Amount != null) {
            wonAmount += o.Amount;
          }
        } else {
          lostCount++;
          if (o.Amount != null) {
            lostAmount += o.Amount;
          }
        }
      }

      Boolean hasHistory =
        (stageChanges + amountChanges + closeDateChanges) > 0;
      Boolean hasClosed = (wonCount + lostCount) > 0;

      if (!hasHistory && !hasClosed) {
        res.deltas = 'No recorded pipeline movement this period.';
      } else {
        List<String> parts = new List<String>();
        parts.add(stageChanges + ' stage changes');
        parts.add(amountChanges + ' amount changes');
        parts.add(
          closeDateChanges +
            ' close-date changes (' +
            pushedOut +
            ' pushed out)'
        );
        parts.add(
          'Closed Won: ' +
            wonCount +
            ' (' +
            wonAmount +
            '); Closed Lost: ' +
            lostCount +
            ' (' +
            lostAmount +
            ')'
        );
        String summary = String.join(parts, '. ') + '.';
        if (!examples.isEmpty()) {
          summary += ' Examples: ' + String.join(examples, '; ') + '.';
        }
        res.deltas = summary;
      }
      res.deltas = 'Period: ' + period.periodName + '. ' + res.deltas;
      if (!historyAvailable || !hasHistory) {
        res.deltas += ' Note: no Opportunity field history was found, so stage, amount and date changes may be missing. Check that field history tracking is on.';
      }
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
