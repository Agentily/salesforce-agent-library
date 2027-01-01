/** Shared by the Admin_Assistant actions: who may use them, and which access counts. Read-only. */
public with sharing class AA_Security {
  /** Powerful system permissions, in the order they are reported. */
  private static final Map<String, String> POWERS = new Map<String, String>{
    'PermissionsModifyAllData' => 'Modify All Data',
    'PermissionsViewAllData' => 'View All Data',
    'PermissionsManageUsers' => 'Manage Users',
    'PermissionsAssignPermissionSets' => 'Assign Permission Sets',
    'PermissionsManageProfilesPermissionsets' => 'Manage Profiles and Permission Sets',
    'PermissionsCustomizeApplication' => 'Customize Application',
    'PermissionsAuthorApex' => 'Author Apex',
    'PermissionsManageSharing' => 'Manage Sharing',
    'PermissionsDataExport' => 'Weekly Data Export',
    'PermissionsBulkApiHardDelete' => 'Bulk API Hard Delete',
    'PermissionsPasswordNeverExpires' => 'Password Never Expires'
  };

  /**
   * Returns why the running user may not use an action, or null if they may.
   * Permission sets alone cannot open these actions: the user needs the real admin permissions.
   */
  public static String denial(Map<String, String> needed) {
    Map<String, Schema.SObjectField> known = Schema.SObjectType.UserPermissionAccess.fields.getMap();
    List<String> fields = new List<String>();
    for (String f : needed.keySet()) {
      if (known.containsKey(f)) {
        fields.add(f);
      }
    }
    List<SObject> rows = fields.size() == needed.size()
      ? Database.query( // NOPMD - field names are constants checked against the schema
          'SELECT ' +
            String.join(fields, ', ') +
            ' FROM UserPermissionAccess LIMIT 1'
        )
      : new List<SObject>();
    List<String> missing = new List<String>();
    for (String f : needed.keySet()) {
      if (rows.isEmpty() || rows[0].get(f) != true) {
        missing.add(needed.get(f));
      }
    }
    return missing.isEmpty()
      ? null
      : 'You need these permissions to see this: ' +
        String.join(missing, ', ') +
        '. Ask a Salesforce administrator.';
  }

  /** Permission to see other people's access. */
  public static String userAccessDenial() {
    return denial(
      new Map<String, String>{
        'PermissionsViewSetup' => 'View Setup and Configuration',
        'PermissionsManageUsers' => 'Manage Users'
      }
    );
  }

  /** The powers that exist in this org: permission field name to label. */
  public static Map<String, String> powers() {
    Map<String, Schema.SObjectField> known = Schema.SObjectType.PermissionSet.fields.getMap();
    Map<String, String> out = new Map<String, String>();
    for (String f : POWERS.keySet()) {
      if (known.containsKey(f)) {
        out.put(f, POWERS.get(f));
      }
    }
    return out;
  }

  /** SELECT list for permission set assignments, including every power. */
  public static String assignmentQuery(String whereClause) {
    List<String> cols = new List<String>{
      'AssigneeId',
      'Assignee.Name',
      'Assignee.Username',
      'Assignee.LastLoginDate',
      'Assignee.Profile.Name',
      'ExpirationDate',
      'PermissionSetId',
      'PermissionSet.Label',
      'PermissionSet.IsOwnedByProfile',
      'PermissionSet.HasActivationRequired',
      'PermissionSet.Profile.Name',
      'PermissionSetGroup.MasterLabel'
    };
    for (String f : powers().keySet()) {
      cols.add('PermissionSet.' + f);
    }
    return 'SELECT ' +
      String.join(cols, ', ') +
      ' FROM PermissionSetAssignment WHERE ' +
      whereClause;
  }

  /** True when the assignment has not expired. */
  public static Boolean isCurrent(PermissionSetAssignment a) {
    return a.ExpirationDate == null || a.ExpirationDate > System.now();
  }

  /** Where the access comes from, in words. */
  public static String source(PermissionSetAssignment a) {
    String name;
    if (a.PermissionSet.IsOwnedByProfile) {
      name = 'profile ' + a.PermissionSet.Profile.Name;
    } else if (a.PermissionSetGroup.MasterLabel != null) {
      name = 'permission set group ' + a.PermissionSetGroup.MasterLabel;
    } else {
      name = 'permission set ' + a.PermissionSet.Label;
    }
    if (a.PermissionSet.HasActivationRequired) {
      name += ' (only while activated in a session)';
    }
    if (a.ExpirationDate != null) {
      name += ' (until ' + a.ExpirationDate.date().format() + ')';
    }
    return name;
  }

  /** The powers a list of assignments gives, each with its sources. */
  public static List<String> powerLines(List<PermissionSetAssignment> items) {
    Map<String, String> known = powers();
    List<String> lines = new List<String>();
    for (String f : known.keySet()) {
      Set<String> sources = new Set<String>();
      for (PermissionSetAssignment a : items) {
        if (a.getSObject('PermissionSet').get(f) == true) {
          sources.add(source(a));
        }
      }
      if (!sources.isEmpty()) {
        lines.add(
          known.get(f) +
            ' - from ' +
            String.join(new List<String>(sources), '; ')
        );
      }
    }
    return lines;
  }

  /** Finds an object by API name (with or without __c) or label. Null if there is none. */
  public static Schema.DescribeSObjectResult findObject(String text) {
    String wanted = text.trim();
    for (
      String name : new List<String>{
        wanted,
        wanted.replace(' ', '_') + '__c',
        wanted.removeEnd('s')
      }
    ) {
      try {
        return Schema.describeSObjects(
          new List<String>{ name },
          SObjectDescribeOptions.DEFERRED
        )[0];
      } catch (InvalidParameterValueException e) {
        continue;
      }
    }
    List<EntityDefinition> defs = [
      SELECT QualifiedApiName
      FROM EntityDefinition
      WHERE Label = :wanted
      WITH USER_MODE
      LIMIT 1
    ];
    return defs.isEmpty()
      ? null
      : Schema.describeSObjects(
          new List<String>{ defs[0].QualifiedApiName },
          SObjectDescribeOptions.DEFERRED
        )[0];
  }

  /** Cuts long lists and says so. */
  public static String shorten(String v, Integer max) {
    return v.length() > max
      ? v.substring(0, max) + '\n(List shortened. See Setup for the rest.)'
      : v;
  }
}
