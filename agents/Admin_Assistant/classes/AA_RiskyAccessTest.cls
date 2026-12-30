@IsTest
private class AA_RiskyAccessTest {
  @IsTest
  static void listsRunningAdminWithSource() {
    AA_RiskyAccess.Result res = AA_RiskyAccess.execute(
      new List<AA_RiskyAccess.Request>{ new AA_RiskyAccess.Request() }
    )[0];
    Assert.isTrue(res.isSuccess, '' + res.errorMessage);
    Assert.isTrue(
      res.riskSummary.startsWith(
        'Active users with at least one powerful permission: '
      )
    );
    Assert.isTrue(res.riskSummary.contains('Checked: Modify All Data'));
    Assert.isTrue(res.riskSummary.contains(' - from '));
  }

  @IsTest
  static void answersEveryRequest() {
    Integer n = AA_RiskyAccess.execute(
        new List<AA_RiskyAccess.Request>{
          new AA_RiskyAccess.Request(),
          new AA_RiskyAccess.Request()
        }
      )
      .size();
    Assert.areEqual(2, n);
  }

  @IsTest
  static void expiredAndLimitedAssignmentsAreDescribed() {
    PermissionSetAssignment past = new PermissionSetAssignment(
      ExpirationDate = System.now().addDays(-1)
    );
    PermissionSetAssignment future = new PermissionSetAssignment(
      ExpirationDate = System.now().addDays(1)
    );
    Assert.isFalse(AA_Security.isCurrent(past));
    Assert.isTrue(AA_Security.isCurrent(future));
  }
}
