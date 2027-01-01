/** Backs support_history action — target: "apex://RN_SupportHistory" */
public with sharing class RN_SupportHistory {
  public class Request {
    @InvocableVariable(
      label='Account Id'
      description='Account whose support history to review'
      required=true
    )
    public String accountId;
  }
  public class Result {
    @InvocableVariable(
      label='Support Summary'
      description='Human-readable summary of the account recent support cases'
    )
    public String supportSummary;
    @InvocableVariable(
      label='Is Success'
      description='Whether the support history was retrieved successfully'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if the retrieval failed'
    )
    public String errorMessage;
  }
  /**
   * Summarize an account recent support cases.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Support History'
    description='Summarize an account recent support cases'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      try {
        Id acctId = r.accountId;
        if (
          [SELECT COUNT() FROM Account WHERE Id = :acctId WITH USER_MODE] == 0
        ) {
          res.isSuccess = false;
          res.errorMessage = 'Account not found: ' + r.accountId;
          out.add(res);
          continue;
        }
        List<Case> cases = [
          SELECT
            CaseNumber,
            Subject,
            Status,
            Priority,
            IsEscalated,
            IsClosed,
            CreatedDate
          FROM Case
          WHERE AccountId = :acctId
          WITH USER_MODE
          ORDER BY CreatedDate DESC
          LIMIT 15
        ];
        if (cases.isEmpty()) {
          res.supportSummary = 'No recent support cases for this account.';
          res.isSuccess = true;
          out.add(res);
          continue;
        }
        Integer escalatedCount = 0;
        Integer openCount = 0;
        List<String> lines = new List<String>();
        for (Case c : cases) {
          if (c.IsEscalated) {
            escalatedCount++;
          }
          if (!c.IsClosed) {
            openCount++;
          }
          String line =
            c.CaseNumber +
            ' — ' +
            c.Subject +
            ' — ' +
            c.Status +
            '/' +
            c.Priority;
          if (c.IsEscalated) {
            line += ' (Escalated)';
          }
          lines.add(line);
        }
        String header =
          'Showing ' +
          cases.size() +
          ' recent case(s): ' +
          openCount +
          ' open, ' +
          escalatedCount +
          ' escalated.';
        res.supportSummary = header + '\n' + String.join(lines, '\n');
        res.isSuccess = true;
      } catch (Exception e) {
        res.isSuccess = false;
        res.errorMessage = safeMessage(e);
      }
      out.add(res);
    }
    return out;
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    return 'Something went wrong. You may not have access to this data.';
  }
}
