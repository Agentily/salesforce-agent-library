/** Backs Agentforce action scan_duplicates — target: "apex://DQ_DuplicateScan" */
public with sharing class DQ_DuplicateScan {
  // Match key per supported object: Account by Name, Contact by Email.
  private static final Map<String, String> MATCH_FIELD = new Map<String, String>{
    'Account' => 'Name',
    'Contact' => 'Email'
  };

  public class Request {
    @InvocableVariable(
      label='Object Name'
      description='API name of the object to scan (Account or Contact). Defaults to Account when blank.'
      required=false
    )
    public String objectName;
  }

  public class Result {
    @InvocableVariable(
      label='Duplicates Summary'
      description='Groups of likely duplicate records with match key and record counts'
    )
    public String duplicatesSummary;
    @InvocableVariable(
      label='Match Count'
      description='Number of duplicate groups found (as text)'
    )
    public String matchCount;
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
   * Scan an object for groups of likely duplicate records.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='DQ Duplicate Scan'
    description='Scan an object for groups of likely duplicate records'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      out.add(scan(req));
    }
    return out;
  }

  private static Result scan(Request req) {
    Result res = new Result();
    try {
      String obj = (req.objectName == null || String.isBlank(req.objectName))
        ? 'Account'
        : req.objectName.trim();

      String matchedKey = null;
      for (String k : MATCH_FIELD.keySet()) {
        if (k.equalsIgnoreCase(obj)) {
          matchedKey = k;
          break;
        }
      }
      if (matchedKey == null) {
        res.isSuccess = false;
        res.errorMessage =
          'Duplicate scan supports Account (by Name) and Contact (by Email) only. Received: ' +
          obj;
        return res;
      }

      String field = MATCH_FIELD.get(matchedKey);
      String q =
        'SELECT ' +
        field +
        ' dupKey, COUNT(Id) cnt FROM ' +
        matchedKey +
        ' WHERE ' +
        field +
        ' != null GROUP BY ' +
        field +
        ' HAVING COUNT(Id) > 1 ORDER BY COUNT(Id) DESC LIMIT 50';
      // Safe: every name in q comes from the constant map above, not user input.
      List<AggregateResult> groups = Database.query(q, AccessLevel.USER_MODE); // NOPMD

      if (groups.isEmpty()) {
        res.duplicatesSummary =
          'No likely duplicates found on ' +
          matchedKey +
          ' (matched by ' +
          field +
          ').';
        res.matchCount = '0';
        res.isSuccess = true;
        return res;
      }

      List<String> lines = new List<String>();
      Integer totalDupRecords = 0;
      for (AggregateResult ar : groups) {
        Object keyVal = ar.get('dupKey');
        Integer cnt = (Integer) ar.get('cnt');
        totalDupRecords += cnt;
        lines.add(
          '"' +
            String.valueOf(keyVal) +
            '" — ' +
            cnt +
            ' records (matched by ' +
            field +
            ')'
        );
      }

      res.duplicatesSummary =
        'Found ' +
        groups.size() +
        ' duplicate group(s) on ' +
        matchedKey +
        ' covering ' +
        totalDupRecords +
        ' records:\n' +
        String.join(lines, '\n');
      res.matchCount = String.valueOf(groups.size());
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
