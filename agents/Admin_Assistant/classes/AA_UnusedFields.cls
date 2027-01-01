/** Backs Admin_Assistant action find_unused_fields - target: "apex://AA_UnusedFields". Read-only. */
public with sharing class AA_UnusedFields {
  @TestVisible
  private static final Integer SAMPLE = 2000;
  private static final Integer LONG_TEXT = 255;

  public class Request {
    @InvocableVariable(
      label='Object'
      description='Object API name or label'
      required=true
    )
    public String objectName;
  }
  public class Result {
    @InvocableVariable(
      label='Field Summary'
      description='Custom fields with no or few values in the records checked, and what was not checked'
    )
    public String fieldSummary;
    @InvocableVariable(label='Is Success' description='Whether the check ran')
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Why the check could not run'
    )
    public String errorMessage;
  }
  private class FieldException extends Exception {
  }

  /**
   * Find custom fields with few or no values in recent records. Needs View Setup and Customize Application.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Find Unused Fields'
    description='Find custom fields with few or no values in recent records. Needs View Setup and Customize Application.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    String denied = AA_Security.denial(
      new Map<String, String>{
        'PermissionsViewSetup' => 'View Setup and Configuration',
        'PermissionsCustomizeApplication' => 'Customize Application'
      }
    );
    for (Request r : requests) {
      Result res = new Result();
      try {
        if (denied != null) {
          throw new FieldException(denied);
        }
        res.fieldSummary = AA_Security.shorten(check(r.objectName), 5000);
        res.isSuccess = true;
      } catch (Exception e) {
        res.isSuccess = false;
        res.fieldSummary = '';
        res.errorMessage = safeMessage(e);
      }
      out.add(res);
    }
    return out;
  }

  private static String check(String objectName) {
    if (String.isBlank(objectName)) {
      throw new FieldException('Say which object to check.');
    }
    Schema.DescribeSObjectResult d = AA_Security.findObject(objectName);
    if (d == null) {
      throw new FieldException('No object found for "' + objectName + '".');
    }
    List<Schema.DescribeFieldResult> custom = new List<Schema.DescribeFieldResult>();
    for (Schema.SObjectField f : d.fields.getMap().values()) {
      if (f.getDescribe().isCustom()) {
        custom.add(f.getDescribe());
      }
    }
    return report(d, custom);
  }

  /** Counts values in the newest records for the given fields. */
  @TestVisible
  private static String report(
    Schema.DescribeSObjectResult d,
    List<Schema.DescribeFieldResult> candidates
  ) {
    if (!d.isQueryable() || !d.fields.getMap().containsKey('createddate')) {
      throw new FieldException(d.getLabel() + ' cannot be checked.');
    }
    String name = d.getLabel() + ' (' + d.getName() + ')';
    if (candidates.isEmpty()) {
      return name + ' has no custom fields that you can see.';
    }
    Map<String, Schema.DescribeFieldResult> fields = new Map<String, Schema.DescribeFieldResult>();
    List<String> skipped = new List<String>();
    List<String> hidden = new List<String>();
    for (Schema.DescribeFieldResult f : candidates) {
      if (!f.isAccessible()) {
        hidden.add(f.getName());
      } else if (canCheck(f)) {
        fields.put(f.getName(), f);
      } else {
        skipped.add(f.getName());
      }
    }
    Map<String, Integer> filled = new Map<String, Integer>();
    for (String f : fields.keySet()) {
      filled.put(f, 0);
    }
    Integer total = 0;
    if (!fields.isEmpty()) {
      String soql =
        'SELECT ' +
        String.join(new List<String>(fields.keySet()), ', ') +
        ' FROM ' +
        d.getName() +
        ' ORDER BY CreatedDate DESC LIMIT ' +
        SAMPLE;
      List<SObject> records = Database.query(soql, AccessLevel.USER_MODE); // NOPMD - names come from the schema
      for (SObject rec : records) {
        total++;
        for (String f : fields.keySet()) {
          Object v = rec.get(f);
          // A checkbox always has a value, so only a ticked one counts as used.
          if (v != null && v != false) {
            filled.put(f, filled.get(f) + 1);
          }
        }
      }
    }
    String text = summary(name, fields, filled, total);
    if (!hidden.isEmpty()) {
      text +=
        '\nNot checked, because your own field access hides them: ' +
        String.join(hidden, ', ');
    }
    if (!skipped.isEmpty()) {
      text +=
        '\nNot checked, because of the field type (formula, auto-number, long text, encrypted or location): ' +
        String.join(skipped, ', ');
    }
    return text;
  }

  private static Boolean canCheck(Schema.DescribeFieldResult f) {
    Boolean longText =
      f.getType() == Schema.DisplayType.TEXTAREA &&
      f.getLength() > LONG_TEXT;
    return !f.isCalculated() &&
      !f.isAutoNumber() &&
      !longText &&
      f.getType() != Schema.DisplayType.ADDRESS &&
      f.getType() != Schema.DisplayType.LOCATION &&
      f.getType() != Schema.DisplayType.ENCRYPTEDSTRING;
  }

  private static String summary(
    String name,
    Map<String, Schema.DescribeFieldResult> fields,
    Map<String, Integer> filled,
    Integer total
  ) {
    List<String> lines = new List<String>{ 'OBJECT: ' + name };
    if (total == 0) {
      lines.add(
        fields.isEmpty()
          ? 'None of its custom fields could be checked.'
          : 'You can see no records, so there is no way to tell which fields are used.'
      );
    } else {
      lines.add(
        'Checked ' +
          fields.size() +
          ' custom fields in ' +
          (total < SAMPLE
            ? 'all ' + total + ' records you can see.'
            : 'the newest ' +
              total +
              ' records you can see. Older records were not checked.')
      );
      List<String> empty = new List<String>();
      List<String> rare = new List<String>();
      for (String f : fields.keySet()) {
        String label = '- ' + fields.get(f).getLabel() + ' (' + f + ')';
        Integer n = filled.get(f);
        if (n == 0) {
          empty.add(label);
        } else if (n * 100 < total * 5) {
          rare.add(label + ': ' + n + ' of ' + total);
        }
      }
      lines.add(
        'No values found: ' +
        (empty.isEmpty() ? 'none' : '\n' + String.join(empty, '\n'))
      );
      lines.add(
        'Filled in under 5% of records: ' +
        (rare.isEmpty() ? 'none' : '\n' + String.join(rare, '\n'))
      );
      lines.add(
        empty.isEmpty() && rare.isEmpty()
          ? 'None of the checked fields looks unused.'
          : 'This is a hint, not proof. These fields may still be used in a flow, code, report or integration. Check "Where is this used?" in Setup before removing one.'
      );
    }
    return String.join(lines, '\n');
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    if (e instanceof FieldException) {
      return e.getMessage();
    }
    return 'Something went wrong. You may not have access to this data.';
  }
}
