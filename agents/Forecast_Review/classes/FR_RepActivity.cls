/** Backs Agentforce action rep_activity — target: "apex://FR_RepActivity" */
public with sharing class FR_RepActivity {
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
      label='Activity Summary'
      description='Rep activity rollup on open opportunities'
    )
    public String activitySummary;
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
   * Roll up rep activity on open opportunities.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Rep Activity'
    description='Roll up rep activity on open opportunities'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      out.add(rollUp(FR_Period.resolve(req.period)));
    }
    return out;
  }

  private static Result rollUp(FR_Period period) {
    Datetime fromTime = Datetime.newInstance(
      period.startDate,
      Time.newInstance(0, 0, 0, 0)
    );
    Datetime toTime = Datetime.newInstance(
      period.endDate.addDays(1),
      Time.newInstance(0, 0, 0, 0)
    );
    Result res = new Result();
    try {
      // Open opportunities closing in the period.
      List<Opportunity> opps = [
        SELECT Id, OwnerId, Owner.Name
        FROM Opportunity
        WHERE
          IsClosed = FALSE
          AND CloseDate >= :period.startDate
          AND CloseDate <= :period.endDate
        WITH USER_MODE
      ];

      if (opps.isEmpty()) {
        res.activitySummary = 'No open opportunities this period.';
        res.isSuccess = true;
        return res;
      }

      // Map opp Id -> owner Id, and collect owner names + per-owner opp counts.
      Set<Id> oppIds = new Set<Id>();
      Map<Id, Id> oppToOwner = new Map<Id, Id>();
      Map<Id, String> ownerName = new Map<Id, String>();
      Map<Id, Integer> oppCountByOwner = new Map<Id, Integer>();
      for (Opportunity o : opps) {
        oppIds.add(o.Id);
        oppToOwner.put(o.Id, o.OwnerId);
        ownerName.put(
          o.OwnerId,
          o.Owner != null ? o.Owner.Name : String.valueOf(o.OwnerId)
        );
        Integer c = oppCountByOwner.get(o.OwnerId);
        oppCountByOwner.put(o.OwnerId, c == null ? 1 : c + 1);
      }

      // Activity counts per owner and per opp (Tasks + Events created in the period).
      Map<Id, Integer> activityCountByOwner = new Map<Id, Integer>();
      Set<Id> oppsWithActivity = new Set<Id>();

      for (Task t : [
        SELECT WhatId
        FROM Task
        WHERE
          WhatId IN :oppIds
          AND CreatedDate >= :fromTime
          AND CreatedDate < :toTime
        WITH USER_MODE
      ]) {
        tally(t.WhatId, oppToOwner, activityCountByOwner, oppsWithActivity);
      }
      for (Event ev : [
        SELECT WhatId
        FROM Event
        WHERE
          WhatId IN :oppIds
          AND CreatedDate >= :fromTime
          AND CreatedDate < :toTime
        WITH USER_MODE
      ]) {
        tally(ev.WhatId, oppToOwner, activityCountByOwner, oppsWithActivity);
      }

      // Build compact summary: one line per owner.
      List<String> lines = new List<String>();
      for (Id ownerId : oppCountByOwner.keySet()) {
        Integer acts = activityCountByOwner.get(ownerId);
        lines.add(
          ownerName.get(ownerId) +
            ' — ' +
            oppCountByOwner.get(ownerId) +
            ' open opps — ' +
            (acts == null ? 0 : acts) +
            ' activities'
        );
      }

      // Flag open opps with zero recent activity.
      Integer oppsNoActivity = 0;
      for (Id oppId : oppIds) {
        if (!oppsWithActivity.contains(oppId)) {
          oppsNoActivity++;
        }
      }
      lines.add(
        'Note: ' +
          oppsNoActivity +
          ' open opp(s) with no activity logged in ' +
          period.periodName +
          '.'
      );

      res.activitySummary = String.join(lines, '\n');
      res.isSuccess = true;
    } catch (Exception e) {
      res.isSuccess = false;
      res.errorMessage = safeMessage(e);
    }
    return res;
  }

  private static void tally(
    Id whatId,
    Map<Id, Id> oppToOwner,
    Map<Id, Integer> activityCountByOwner,
    Set<Id> oppsWithActivity
  ) {
    if (whatId == null || !oppToOwner.containsKey(whatId)) {
      return;
    }
    oppsWithActivity.add(whatId);
    Id ownerId = oppToOwner.get(whatId);
    Integer c = activityCountByOwner.get(ownerId);
    activityCountByOwner.put(ownerId, c == null ? 1 : c + 1);
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    return 'Something went wrong. You may not have access to this data.';
  }
}
