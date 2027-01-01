/** Backs Admin_Assistant action explain_access - target: "apex://AA_UserAccess". Read-only. */
public with sharing class AA_UserAccess {
  public class Request {
    @InvocableVariable(
      label='User'
      description='Name, username, email or user Id of the person to explain'
      required=true
    )
    public String userText;
    @InvocableVariable(
      label='Object'
      description='Optional object API name or label. Blank for a general overview.'
    )
    public String objectName;
    @InvocableVariable(
      label='Field'
      description='Optional field API name or label on that object'
    )
    public String fieldName;
  }
  public class Result {
    @InvocableVariable(
      label='Access Summary'
      description='What the user can do and where each part of the access comes from'
    )
    public String accessSummary;
    @InvocableVariable(
      label='Is Success'
      description='Whether the access was read'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Why the access could not be read'
    )
    public String errorMessage;
  }
  private class AccessException extends Exception {
  }

  /**
   * Explain a user's access and where it comes from. Needs View Setup and Manage Users.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Explain User Access'
    description='Explain a user\'s access and where it comes from. Needs View Setup and Manage Users.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    String denied = AA_Security.userAccessDenial();
    for (Request r : requests) {
      Result res = new Result();
      try {
        if (denied != null) {
          throw new AccessException(denied);
        }
        res.accessSummary = AA_Security.shorten(explain(r), 5000);
        res.isSuccess = true;
      } catch (Exception e) {
        res.isSuccess = false;
        res.accessSummary = '';
        res.errorMessage = safeMessage(e);
      }
      out.add(res);
    }
    return out;
  }

  private static String explain(Request r) {
    User u = findUser(r.userText);
    List<PermissionSetAssignment> assigned = Database.queryWithBinds( // NOPMD - built from constants, value is bound
      AA_Security.assignmentQuery('AssigneeId = :uid'),
      new Map<String, Object>{ 'uid' => u.Id },
      AccessLevel.USER_MODE
    );
    List<PermissionSetAssignment> items = new List<PermissionSetAssignment>();
    for (PermissionSetAssignment a : assigned) {
      if (AA_Security.isCurrent(a)) {
        items.add(a);
      }
    }
    List<String> lines = new List<String>{
      'USER: ' +
      u.Name +
      ' (' +
      u.Username +
      ')',
      'Status: ' +
      (u.IsActive
        ? 'active'
        : 'INACTIVE - cannot log in, so none of this access works now')
    };
    if (String.isBlank(r.objectName)) {
      if (!String.isBlank(r.fieldName)) {
        throw new AccessException('Say which object the field is on.');
      }
      lines.addAll(overview(u, items));
    } else {
      lines.addAll(objectAccess(items, r.objectName, r.fieldName));
    }
    return String.join(lines, '\n');
  }

  private static User findUser(String text) {
    if (String.isBlank(text)) {
      throw new AccessException('Say which user: name, username or Id.');
    }
    String t = text.trim();
    Id uid = t instanceof Id ? (Id) t : null;
    List<User> found = [
      SELECT
        Id,
        Name,
        Username,
        IsActive,
        Profile.Name,
        Profile.UserLicense.Name,
        UserRole.Name,
        LastLoginDate
      FROM User
      WHERE Id = :uid OR Username = :t OR Email = :t OR Name = :t
      WITH USER_MODE
      ORDER BY IsActive DESC, Name
      LIMIT 6
    ];
    if (found.isEmpty() && t.length() > 1) {
      String pattern = '%' + t.replace('%', '\\%').replace('_', '\\_') + '%';
      found = [
        SELECT
          Id,
          Name,
          Username,
          IsActive,
          Profile.Name,
          Profile.UserLicense.Name,
          UserRole.Name,
          LastLoginDate
        FROM User
        WHERE Name LIKE :pattern
        WITH USER_MODE
        ORDER BY IsActive DESC, Name
        LIMIT 6
      ];
    }
    if (found.isEmpty()) {
      throw new AccessException('No user found for "' + t + '".');
    }
    if (found.size() > 1) {
      List<String> names = new List<String>();
      for (User u : found) {
        names.add(u.Name + ' (' + u.Username + ')');
      }
      throw new AccessException(
        'More than one user matches "' +
          t +
          '". Ask which username is meant: ' +
          String.join(names, '; ') +
          (found.size() == 6 ? '; and possibly more' : '')
      );
    }
    return found[0];
  }

  private static List<String> overview(
    User u,
    List<PermissionSetAssignment> items
  ) {
    List<String> lines = new List<String>{
      'Profile: ' + u.Profile.Name,
      'License: ' + u.Profile.UserLicense.Name,
      'Role: ' + (u.UserRole.Name == null ? 'none' : u.UserRole.Name),
      'Last login: ' +
      (u.LastLoginDate == null ? 'never' : u.LastLoginDate.date().format()),
      'Permission sets and groups:'
    };
    Integer before = lines.size();
    for (PermissionSetAssignment a : items) {
      if (!a.PermissionSet.IsOwnedByProfile) {
        lines.add('- ' + AA_Security.source(a));
      }
    }
    if (lines.size() == before) {
      lines.add('- none');
    }
    lines.add('Powerful permissions:');
    List<String> powers = AA_Security.powerLines(items);
    lines.add(
      powers.isEmpty()
        ? '- none of those checked'
        : '- ' + String.join(powers, '\n- ')
    );
    return lines;
  }

  private static List<String> objectAccess(
    List<PermissionSetAssignment> items,
    String objectName,
    String fieldName
  ) {
    Schema.DescribeSObjectResult d = AA_Security.findObject(objectName);
    if (d == null) {
      throw new AccessException('No object found for "' + objectName + '".');
    }
    Map<Id, PermissionSetAssignment> byId = new Map<Id, PermissionSetAssignment>();
    for (PermissionSetAssignment a : items) {
      byId.put(a.PermissionSetId, a);
    }
    List<String> lines = new List<String>{
      'OBJECT: ' +
      d.getLabel() +
      ' (' +
      d.getName() +
      ')'
    };
    Map<String, Set<String>> rights = new Map<String, Set<String>>();
    for (
      String k : new List<String>{
        'Read',
        'Create',
        'Edit',
        'Delete',
        'View All Records',
        'Modify All Records'
      }
    ) {
      rights.put(k, new Set<String>());
    }
    for (ObjectPermissions p : [
      SELECT
        ParentId,
        PermissionsRead,
        PermissionsCreate,
        PermissionsEdit,
        PermissionsDelete,
        PermissionsViewAllRecords,
        PermissionsModifyAllRecords
      FROM ObjectPermissions
      WHERE ParentId IN :byId.keySet() AND SobjectType = :d.getName()
      WITH USER_MODE
    ]) {
      String src = AA_Security.source(byId.get(p.ParentId));
      note(rights, 'Read', p.PermissionsRead, src);
      note(rights, 'Create', p.PermissionsCreate, src);
      note(rights, 'Edit', p.PermissionsEdit, src);
      note(rights, 'Delete', p.PermissionsDelete, src);
      note(rights, 'View All Records', p.PermissionsViewAllRecords, src);
      note(rights, 'Modify All Records', p.PermissionsModifyAllRecords, src);
    }
    lines.addAll(describe(rights));
    for (String power : AA_Security.powerLines(items)) {
      if (
        power.startsWith('Modify All Data') || power.startsWith('View All Data')
      ) {
        lines.add('Also applies to every object: ' + power);
      }
    }
    if (!String.isBlank(fieldName)) {
      lines.addAll(fieldAccess(byId, d, fieldName));
    }
    lines.add(
      'Note: this shows object and field permissions. Which records the user can open also depends on sharing.'
    );
    return lines;
  }

  private static List<String> fieldAccess(
    Map<Id, PermissionSetAssignment> byId,
    Schema.DescribeSObjectResult d,
    String fieldName
  ) {
    Schema.DescribeFieldResult f;
    String wanted = fieldName.trim();
    for (Schema.SObjectField candidate : d.fields.getMap().values()) {
      Schema.DescribeFieldResult x = candidate.getDescribe();
      if (
        x.getName().equalsIgnoreCase(wanted) ||
        x.getName().equalsIgnoreCase(wanted.replace(' ', '_') + '__c') ||
        x.getLabel().equalsIgnoreCase(wanted)
      ) {
        f = x;
        break;
      }
    }
    if (f == null) {
      throw new AccessException(
        'No field "' + wanted + '" that you can see on ' + d.getLabel() + '.'
      );
    }
    List<String> lines = new List<String>{
      'FIELD: ' +
      f.getLabel() +
      ' (' +
      f.getName() +
      ')'
    };
    if (!f.isPermissionable()) {
      lines.add(
        'Field permissions cannot be set for this field, for example because it is required or a system field. Anyone with access to the object can see it.'
      );
      return lines;
    }
    Map<String, Set<String>> rights = new Map<String, Set<String>>{
      'Field read' => new Set<String>(),
      'Field edit' => new Set<String>()
    };
    String key = d.getName() + '.' + f.getName();
    for (FieldPermissions p : [
      SELECT ParentId, PermissionsRead, PermissionsEdit
      FROM FieldPermissions
      WHERE
        ParentId IN :byId.keySet()
        AND SobjectType = :d.getName()
        AND Field = :key
      WITH USER_MODE
    ]) {
      String src = AA_Security.source(byId.get(p.ParentId));
      note(rights, 'Field read', p.PermissionsRead, src);
      note(rights, 'Field edit', p.PermissionsEdit, src);
    }
    lines.addAll(describe(rights));
    return lines;
  }

  private static void note(
    Map<String, Set<String>> rights,
    String right,
    Boolean granted,
    String src
  ) {
    if (granted) {
      rights.get(right).add(src);
    }
  }

  private static List<String> describe(Map<String, Set<String>> rights) {
    List<String> lines = new List<String>();
    for (String k : rights.keySet()) {
      Set<String> src = rights.get(k);
      lines.add(
        '- ' +
          k +
          ': ' +
          (src.isEmpty()
            ? 'no permission found'
            : 'yes, from ' + String.join(new List<String>(src), '; '))
      );
    }
    return lines;
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    if (e instanceof AccessException) {
      return e.getMessage();
    }
    if (e instanceof DmlException && ((DmlException) e).getNumDml() > 0) {
      return ((DmlException) e).getDmlMessage(0);
    }
    return 'Something went wrong. You may not have access to this data.';
  }
}
