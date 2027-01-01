/** Backs Executive_Briefing action review_cases — target: "apex://EB_RecentCases" */
public with sharing class EB_RecentCases {
  public class Request {
    @InvocableVariable(
      label='Account Id'
      description='Account record Id'
      required=true
    )
    public String accountId;
  }
  public class Result {
    @InvocableVariable(
      label='Cases Summary'
      description='Compact plain-text service-health summary: recent cases (subject/status/priority), open count, escalated count'
    )
    public String casesSummary;
    @InvocableVariable(
      label='Is Success'
      description='Whether the cases summary was built'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if the summary could not be built'
    )
    public String errorMessage;
  }
  /**
   * Read an Account recent Cases and return a compact service-health summary.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Review Recent Cases'
    description='Read an Account recent Cases and return a compact service-health summary'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      try {
        if (String.isBlank(r.accountId)) {
          res.isSuccess = false;
          res.errorMessage = 'Account Id is required';
          res.casesSummary = 'No Account Id provided';
          out.add(res);
          continue;
        }

        List<Account> accts = [
          SELECT Id, Name
          FROM Account
          WHERE Id = :r.accountId
          WITH USER_MODE
          LIMIT 1
        ];
        if (accts.isEmpty()) {
          res.isSuccess = false;
          res.errorMessage = 'Account not found: ' + r.accountId;
          res.casesSummary = 'No Account found for Id ' + r.accountId;
          out.add(res);
          continue;
        }

        List<Case> cases = [
          SELECT CaseNumber, Subject, Status, Priority, IsClosed, IsEscalated
          FROM Case
          WHERE AccountId = :r.accountId
          WITH USER_MODE
          ORDER BY CreatedDate DESC
          LIMIT 50
        ];

        res.casesSummary = buildSummary(accts[0], cases);
        res.isSuccess = true;
      } catch (Exception e) {
        res.isSuccess = false;
        res.errorMessage = safeMessage(e);
        if (res.casesSummary == null) {
          res.casesSummary =
            'Unable to build cases summary for Id ' + r.accountId;
        }
      }
      out.add(res);
    }
    return out;
  }

  private static String buildSummary(Account acct, List<Case> cases) {
    Integer openCount = 0;
    Integer escalatedCount = 0;
    for (Case c : cases) {
      if (!c.IsClosed) {
        openCount++;
      }
      if (c.IsEscalated) {
        escalatedCount++;
      }
    }

    List<String> lines = new List<String>();
    lines.add('SERVICE HEALTH: ' + acct.Name);
    lines.add(
      'Cases (recent): ' +
        cases.size() +
        ' | Open: ' +
        openCount +
        ' | Escalated: ' +
        escalatedCount
    );

    lines.add('');
    lines.add('RECENT CASES:');
    if (cases.isEmpty()) {
      lines.add('- none on record');
    } else {
      Integer shown = 0;
      for (Case c : cases) {
        if (shown >= 10) {
          break;
        }
        shown++;
        lines.add(
          '- ' +
            valueOrDash(c.Subject) +
            ' [' +
            valueOrDash(c.Status) +
            ', ' +
            valueOrDash(c.Priority) +
            ']' +
            (c.IsEscalated ? ' [escalated]' : '')
        );
      }
    }

    return truncate(String.join(lines, '\n'), 1500);
  }

  private static String valueOrDash(String v) {
    return String.isBlank(v) ? '-' : v;
  }

  private static String truncate(String v, Integer max) {
    if (v == null) {
      return '';
    }
    return v.length() > max ? v.substring(0, max) : v;
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    return 'Something went wrong. You may not have access to this data.';
  }
}
