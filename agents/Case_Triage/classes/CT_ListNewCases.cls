/** Backs Case_Triage action list_new — target: "apex://CT_ListNewCases". Read-only. */
public with sharing class CT_ListNewCases {
  private static final Integer MAX_CASES = 10;

  public class Request {
    @InvocableVariable(
      label='Queue Name'
      description='Only cases owned by this queue. Blank or "all" for every owner.'
    )
    public String queueName;
  }
  public class Result {
    @InvocableVariable(
      label='Cases Summary'
      description='Oldest new cases, one per line'
    )
    public String casesSummary = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the search worked'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Why it failed, if it did'
    )
    public String errorMessage = '';
  }

  /**
   * List the oldest open cases still in the default.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='CT List New Cases'
    description='List the oldest open cases still in the default (new) status'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      Result res = new Result();
      try {
        res.casesSummary = summarize(req.queueName);
        res.isSuccess = true;
      } catch (Exception e) {
        res.isSuccess = false;
        res.errorMessage = 'Cases could not be read: ' + safeMessage(e);
      }
      out.add(res);
    }
    return out;
  }

  private static String summarize(String queueName) {
    String newStatus = defaultStatus();
    String scope = ' with status ' + newStatus;
    String filter = 'IsClosed = FALSE AND Status = :newStatus';
    Id queueId = null;
    if (String.isNotBlank(queueName) && !queueName.equalsIgnoreCase('all')) {
      Map<String, Group> queues = CT_CaseContext.caseQueues();
      Group queue = queues.get(queueName.trim().toLowerCase());
      if (queue == null) {
        List<String> names = new List<String>();
        for (Group q : queues.values()) {
          names.add(q.Name);
        }
        return 'No queue named "' +
          queueName +
          '" accepts cases. Queues that do: ' +
          (names.isEmpty() ? 'none' : String.join(names, ', ')) +
          '.';
      }
      queueId = queue.Id;
      filter += ' AND OwnerId = :queueId';
      scope += ' in queue ' + queue.Name;
    }
    Map<String, Object> binds = new Map<String, Object>{
      'newStatus' => newStatus,
      'queueId' => queueId
    };
    Integer total = Database.countQueryWithBinds(
      'SELECT COUNT() FROM Case WHERE ' + filter,
      binds,
      AccessLevel.USER_MODE
    );
    if (total == 0) {
      return 'No open cases' + scope + '.';
    }
    List<String> lines = new List<String>();
    for (
      Case c : (List<Case>) Database.queryWithBinds(
        'SELECT CaseNumber, Subject, Priority, Origin, CreatedDate, Owner.Name FROM Case WHERE ' +
          filter +
          ' ORDER BY CreatedDate ASC LIMIT ' +
          MAX_CASES,
        binds,
        AccessLevel.USER_MODE
      )
    ) {
      lines.add(
        String.join(
          new List<String>{
            c.CaseNumber,
            c.Subject == null ? '(no subject)' : c.Subject,
            'priority ' + (c.Priority == null ? 'not set' : c.Priority),
            'owner ' + c.Owner.Name,
            'created ' + c.CreatedDate.format('yyyy-MM-dd')
          },
          ' | '
        )
      );
    }
    return total +
      ' open case(s)' +
      scope +
      '. Oldest ' +
      lines.size() +
      ':\n' +
      String.join(lines, '\n');
  }

  private static String defaultStatus() {
    List<Schema.PicklistEntry> entries = Case.Status.getDescribe()
      .getPicklistValues();
    for (Schema.PicklistEntry p : entries) {
      if (p.isDefaultValue()) {
        return p.getValue();
      }
    }
    return entries[0].getValue();
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    if (e instanceof DmlException && ((DmlException) e).getNumDml() > 0) {
      return ((DmlException) e).getDmlMessage(0);
    }
    return 'Something went wrong. You may not have access to this data.';
  }
}
