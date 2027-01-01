/** Backs Renewals action health_score — target: "apex://RN_HealthScore" */
public with sharing class RN_HealthScore {
  public class Request {
    @InvocableVariable(
      label='Account Id'
      description='Account to assess'
      required=true
    )
    public String accountId;
  }
  public class Result {
    @InvocableVariable(
      label='Account Id'
      description='Account that was assessed (echo of input)'
    )
    public String accountId;
    @InvocableVariable(
      label='Health Summary'
      description='Multi-line health band plus supporting counts'
    )
    public String healthSummary;
    @InvocableVariable(
      label='Is Success'
      description='Whether the assessment completed successfully'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if the assessment failed'
    )
    public String errorMessage;
  }
  /**
   * Assess an account renewal health.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Account Health Score'
    description='Assess an account renewal health'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      out.add(assess(r.accountId));
    }
    return out;
  }

  private static Result assess(String accountId) {
    Result res = new Result();
    res.accountId = accountId;
    try {
      List<Account> accts = [
        SELECT Id, Name
        FROM Account
        WHERE Id = :accountId
        WITH USER_MODE
        LIMIT 1
      ];
      if (accts.isEmpty()) {
        res.isSuccess = false;
        res.errorMessage = 'Account not found: ' + accountId;
        return res;
      }
      Account acct = accts[0];

      Integer openCases = [
        SELECT COUNT()
        FROM Case
        WHERE AccountId = :accountId AND IsClosed = FALSE
        WITH USER_MODE
      ];

      DateTime windowStart = System.now().addDays(-180);
      Integer recentCases = [
        SELECT COUNT()
        FROM Case
        WHERE AccountId = :accountId AND CreatedDate >= :windowStart
        WITH USER_MODE
      ];

      Date lastActivity = null;
      for (Task t : [
        SELECT ActivityDate
        FROM Task
        WHERE
          (AccountId = :accountId
          OR WhatId = :accountId)
          AND ActivityDate != NULL
        WITH USER_MODE
        ORDER BY ActivityDate DESC
        LIMIT 1
      ]) {
        lastActivity = t.ActivityDate;
      }
      for (Event e : [
        SELECT ActivityDate
        FROM Event
        WHERE
          (AccountId = :accountId
          OR WhatId = :accountId)
          AND ActivityDate != NULL
        WITH USER_MODE
        ORDER BY ActivityDate DESC
        LIMIT 1
      ]) {
        if (lastActivity == null || e.ActivityDate > lastActivity) {
          lastActivity = e.ActivityDate;
        }
      }

      Integer wonOpps = [
        SELECT COUNT()
        FROM Opportunity
        WHERE AccountId = :accountId AND IsWon = TRUE
        WITH USER_MODE
      ];
      Integer lostOpps = [
        SELECT COUNT()
        FROM Opportunity
        WHERE AccountId = :accountId AND IsClosed = TRUE AND IsWon = FALSE
        WITH USER_MODE
      ];

      Boolean hasRecentActivity =
        lastActivity != null &&
        lastActivity >= System.today().addDays(-180);

      String band;
      if (openCases > 3 || !hasRecentActivity) {
        band = 'At Risk';
      } else if (hasRecentActivity && openCases <= 1) {
        band = 'Healthy';
      } else {
        band = 'Watch';
      }

      List<String> lines = new List<String>();
      lines.add('Account: ' + acct.Name);
      lines.add('Health band: ' + band);
      lines.add('Open cases: ' + openCases);
      lines.add('Cases (last 180 days): ' + recentCases);
      lines.add(
        'Last activity: ' +
        (lastActivity == null ? 'none' : String.valueOf(lastActivity))
      );
      lines.add('Opportunities won: ' + wonOpps);
      lines.add('Opportunities lost: ' + lostOpps);

      res.healthSummary = String.join(lines, '\n');
      res.isSuccess = true;
    } catch (Exception ex) {
      res.isSuccess = false;
      res.errorMessage = ex.getMessage();
    }
    return res;
  }
}
