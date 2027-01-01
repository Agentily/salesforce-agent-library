/**
 * Backs Agentforce action remediate — target: "apex://DQ_Remediate".
 * The ONLY write in the Data_Quality agent. The agent MUST confirm the exact
 * record/field/value with the user before invoking this. Runs with the user's own
 * sharing, object and field permissions, and only on the objects this agent scans.
 */
public with sharing class DQ_Remediate {
  private static final Set<String> SUPPORTED = new Set<String>{
    'Account',
    'Contact'
  };

  public class Request {
    @InvocableVariable(
      label='Record Id'
      description='Id of the record to update'
      required=true
    )
    public String recordId;
    @InvocableVariable(
      label='Field Name'
      description='API name of the field to set (e.g. Industry)'
      required=true
    )
    public String fieldName;
    @InvocableVariable(
      label='New Value'
      description='New value to set on the field, supplied as text'
      required=true
    )
    public String newValue;
  }

  public class Result {
    @InvocableVariable(
      label='Is Success'
      description='Whether the update succeeded'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if it failed'
    )
    public String errorMessage;
  }

  /**
   * Set a single field to a new value on a single record.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='DQ Remediate'
    description='Set a single field to a new value on a single record (write; requires prior user confirmation)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      out.add(remediate(req));
    }
    return out;
  }

  private static Result remediate(Request req) {
    Result res = new Result();
    try {
      if (String.isBlank(req.recordId) || String.isBlank(req.fieldName)) {
        res.isSuccess = false;
        res.errorMessage = 'recordId and fieldName are both required.';
        return res;
      }

      Id rid;
      try {
        rid = (Id) req.recordId;
      } catch (Exception e) {
        res.isSuccess = false;
        res.errorMessage = 'Invalid record id: ' + req.recordId;
        return res;
      }

      Schema.SObjectType sot = rid.getSObjectType();
      Schema.DescribeSObjectResult dsr = sot.getDescribe();
      if (!SUPPORTED.contains(dsr.getName())) {
        res.isSuccess = false;
        res.errorMessage =
          'Only Account and Contact can be remediated. Received: ' +
          dsr.getName();
        return res;
      }
      if (!dsr.isUpdateable()) {
        res.isSuccess = false;
        res.errorMessage =
          'You do not have permission to update ' +
          dsr.getName() +
          ' records.';
        return res;
      }

      Map<String, Schema.SObjectField> fieldMap = dsr.fields.getMap();
      Schema.SObjectField targetField = null;
      String resolvedName = null;
      for (String fName : fieldMap.keySet()) {
        if (fName.equalsIgnoreCase(req.fieldName)) {
          targetField = fieldMap.get(fName);
          resolvedName = fName;
          break;
        }
      }
      if (targetField == null) {
        res.isSuccess = false;
        res.errorMessage =
          'Field ' +
          req.fieldName +
          ' not found on ' +
          dsr.getName() +
          '.';
        return res;
      }

      Schema.DescribeFieldResult dfr = targetField.getDescribe();
      if (!dfr.isUpdateable()) {
        res.isSuccess = false;
        res.errorMessage = 'Field ' + resolvedName + ' is not updateable.';
        return res;
      }

      SObject rec = sot.newSObject(rid);
      rec.put(resolvedName, coerce(dfr, req.newValue));
      Database.update(rec, AccessLevel.USER_MODE);

      res.isSuccess = true;
    } catch (Exception e) {
      res.isSuccess = false;
      res.errorMessage = safeMessage(e);
    }
    return res;
  }

  // Best-effort coercion of the text value into the field's data type.
  private static Object coerce(Schema.DescribeFieldResult dfr, String val) {
    if (val == null) {
      return null;
    }
    Schema.DisplayType t = dfr.getType();
    if (t == Schema.DisplayType.BOOLEAN) {
      return Boolean.valueOf(val);
    }
    if (
      t == Schema.DisplayType.CURRENCY ||
      t == Schema.DisplayType.DOUBLE ||
      t == Schema.DisplayType.PERCENT
    ) {
      return Decimal.valueOf(val);
    }
    if (t == Schema.DisplayType.INTEGER) {
      return Integer.valueOf(val);
    }
    if (t == Schema.DisplayType.LONG) {
      return Long.valueOf(val);
    }
    if (t == Schema.DisplayType.DATE) {
      return Date.valueOf(val);
    }
    if (t == Schema.DisplayType.DATETIME) {
      return Datetime.valueOf(val);
    }
    // string, textarea, picklist, url, phone, email, reference, etc.
    return val;
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    if (e instanceof DmlException && ((DmlException) e).getNumDml() > 0) {
      return ((DmlException) e).getDmlMessage(0);
    }
    if (e instanceof TypeException || e instanceof StringException) {
      return 'The value or record Id has the wrong format.';
    }
    return 'Something went wrong. You may not have access to this data.';
  }
}
