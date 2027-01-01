/** Backs Admin_Assistant action find_risky_access - target: "apex://AA_RiskyAccess". Read-only. */
public with sharing class AA_RiskyAccess {
  private static final Integer MAX_ROWS = 2000;
  private static final Integer MAX_USERS = 15;
  private static final Integer STALE_DAYS = 90;

  public class Request {
    @InvocableVariable(
      label='User Status'
      description='Optional. Only active users are reviewed; other values are ignored.'
    )
    public String userStatus;
  }
  public class Result {
    @InvocableVariable(
      label='Risk Summary'
      description='Active users with powerful permissions, where they come from and last login'
    )
    public String riskSummary;
    @InvocableVariable(label='Is Success' description='Whether the review ran')
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Why the review could not run'
    )
    public String errorMessage;
  }

  /**
   * List active users with powerful permissions. Needs View Setup and Manage Users.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Find Risky Access'
    description='List active users with powerful permissions. Needs View Setup and Manage Users.'
  )
  public static List<Result> execute(List<Request> requests) {
    Result res = new Result();
    try {
      res.errorMessage = AA_Security.userAccessDenial();
      res.isSuccess = res.errorMessage == null;
      res.riskSummary = res.isSuccess ? review() : '';
    } catch (Exception e) {
      res.isSuccess = false;
      res.riskSummary = '';
      res.errorMessage = safeMessage(e);
    }
    // The review takes no input, so every request gets the same answer.
    List<Result> out = new List<Result>();
    for (Integer i = 0; i < requests.size(); i++) {
      out.add(res);
    }
    return out;
  }

  private static String review() {
    Map<String, String> powers = AA_Security.powers();
    List<String> anyPower = new List<String>();
    for (String f : powers.keySet()) {
      anyPower.add('PermissionSet.' + f + ' = TRUE');
    }
    List<PermissionSetAssignment> rows = Database.query( // NOPMD - built from constants only
      AA_Security.assignmentQuery(
        'Assignee.IsActive = TRUE AND (' +
          String.join(anyPower, ' OR ') +
          ') ORDER BY Assignee.Name LIMIT ' +
          MAX_ROWS
      ),
      AccessLevel.USER_MODE
    );
    Map<Id, List<PermissionSetAssignment>> byUser = new Map<Id, List<PermissionSetAssignment>>();
    for (PermissionSetAssignment a : rows) {
      if (!AA_Security.isCurrent(a)) {
        continue;
      }
      if (!byUser.containsKey(a.AssigneeId)) {
        byUser.put(a.AssigneeId, new List<PermissionSetAssignment>());
      }
      byUser.get(a.AssigneeId).add(a);
    }

    // Most powers first.
    Map<Integer, List<String>> ranked = new Map<Integer, List<String>>();
    for (List<PermissionSetAssignment> items : byUser.values()) {
      List<String> lines = AA_Security.powerLines(items);
      if (!ranked.containsKey(lines.size())) {
        ranked.put(lines.size(), new List<String>());
      }
      ranked.get(lines.size()).add(userBlock(items[0], lines));
    }
    List<Integer> counts = new List<Integer>(ranked.keySet());
    counts.sort();
    List<String> blocks = new List<String>();
    for (Integer i = counts.size() - 1; i >= 0; i--) {
      blocks.addAll(ranked.get(counts[i]));
    }
    List<String> out = new List<String>{
      'Active users with at least one powerful permission: ' + byUser.size(),
      'Checked: ' + String.join(powers.values(), ', ')
    };
    if (rows.size() == MAX_ROWS) {
      out.add(
        'Only the first ' +
          MAX_ROWS +
          ' assignments were read, so more users may qualify.'
      );
    }
    for (Integer i = 0; i < Math.min(blocks.size(), MAX_USERS); i++) {
      out.add(blocks[i]);
    }
    if (blocks.size() > MAX_USERS) {
      out.add(
        'Showing ' +
          MAX_USERS +
          ' of ' +
          blocks.size() +
          ' users, most permissions first.'
      );
    }
    return AA_Security.shorten(String.join(out, '\n'), 8000);
  }

  private static String userBlock(
    PermissionSetAssignment a,
    List<String> lines
  ) {
    Datetime last = a.Assignee.LastLoginDate;
    String login = last == null
      ? 'never logged in'
      : 'last login ' + last.date().format();
    if (last != null && last < System.now().addDays(-STALE_DAYS)) {
      login += ' (over ' + STALE_DAYS + ' days ago)';
    }
    return '\nUSER: ' +
      a.Assignee.Name +
      ' (' +
      a.Assignee.Username +
      '), ' +
      login +
      '\n- ' +
      String.join(lines, '\n- ');
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    if (e instanceof DmlException && ((DmlException) e).getNumDml() > 0) {
      return ((DmlException) e).getDmlMessage(0);
    }
    return 'Something went wrong. You may not have access to this data.';
  }
}
