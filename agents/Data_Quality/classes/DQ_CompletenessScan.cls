/** Backs Agentforce action scan_completeness — target: "apex://DQ_CompletenessScan" */
public with sharing class DQ_CompletenessScan {
  // Key fields evaluated per supported object.
  private static final Map<String, List<String>> KEY_FIELDS = new Map<String, List<String>>{
    'Account' => new List<String>{
      'Industry',
      'Phone',
      'Website',
      'BillingCity'
    },
    'Contact' => new List<String>{ 'Email', 'Phone', 'Title', 'MailingCity' }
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
      label='Completeness Summary'
      description='Percentage of records missing each key field plus the top offenders'
    )
    public String completenessSummary;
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
   * Scan an object for records missing key fields.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='DQ Completeness Scan'
    description='Scan an object for records missing key fields'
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
      for (String k : KEY_FIELDS.keySet()) {
        if (k.equalsIgnoreCase(obj)) {
          matchedKey = k;
          break;
        }
      }
      if (matchedKey == null) {
        res.isSuccess = false;
        res.errorMessage =
          'Completeness scan supports Account and Contact only. Received: ' +
          obj;
        return res;
      }

      List<String> fields = KEY_FIELDS.get(matchedKey);
      String q =
        'SELECT Id, Name, ' +
        String.join(fields, ', ') +
        ' FROM ' +
        matchedKey +
        ' LIMIT 2000';
      // Safe: every name in q comes from the constant map above, not user input.
      List<SObject> records = Database.query(q, AccessLevel.USER_MODE); // NOPMD

      Integer total = records.size();
      if (total == 0) {
        res.completenessSummary =
          'No ' +
          matchedKey +
          ' records found to evaluate.';
        res.isSuccess = true;
        return res;
      }

      Map<String, Integer> missingByField = new Map<String, Integer>();
      for (String f : fields) {
        missingByField.put(f, 0);
      }

      List<RecordMiss> misses = new List<RecordMiss>();
      for (SObject rec : records) {
        Integer missCount = 0;
        List<String> missingFields = new List<String>();
        for (String f : fields) {
          Object v = rec.get(f);
          if (v == null || String.isBlank(String.valueOf(v))) {
            missingByField.put(f, missingByField.get(f) + 1);
            missCount++;
            missingFields.add(f);
          }
        }
        if (missCount > 0) {
          misses.add(
            new RecordMiss(
              String.valueOf(rec.get('Name')),
              String.valueOf(rec.get('Id')),
              missCount,
              missingFields
            )
          );
        }
      }

      List<String> pctLines = new List<String>();
      for (String f : fields) {
        Integer m = missingByField.get(f);
        Decimal pct = (Decimal.valueOf(m) / total * 100).setScale(1);
        pctLines.add(f + ': ' + m + '/' + total + ' missing (' + pct + '%)');
      }

      misses.sort();
      List<String> offenderLines = new List<String>();
      Integer topN = misses.size() > 10 ? 10 : misses.size();
      for (Integer i = 0; i < topN; i++) {
        RecordMiss rm = misses[i];
        offenderLines.add(
          rm.name +
            ' (' +
            rm.recId +
            ') — missing: ' +
            String.join(rm.missingFields, ', ')
        );
      }

      String summary =
        'Completeness for ' +
        matchedKey +
        ' (' +
        total +
        ' records evaluated' +
        (total == 2000 ? ', first 2000 only' : '') +
        '):\n' +
        String.join(pctLines, '\n');
      if (!offenderLines.isEmpty()) {
        summary += '\n\nTop offenders:\n' + String.join(offenderLines, '\n');
      } else {
        summary += '\n\nAll evaluated records have the key fields populated.';
      }

      res.completenessSummary = summary;
      res.isSuccess = true;
    } catch (Exception e) {
      res.isSuccess = false;
      res.errorMessage = safeMessage(e);
    }
    return res;
  }

  private class RecordMiss implements Comparable {
    public String name;
    public String recId;
    public Integer missCount;
    public List<String> missingFields;

    public RecordMiss(String n, String i, Integer c, List<String> mf) {
      this.name = n;
      this.recId = i;
      this.missCount = c;
      this.missingFields = mf;
    }

    public Integer compareTo(Object o) {
      RecordMiss other = (RecordMiss) o;
      return other.missCount - this.missCount; // descending by missing count
    }
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    return 'Something went wrong. You may not have access to this data.';
  }
}
