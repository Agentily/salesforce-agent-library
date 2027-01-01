@IsTest
private class HR_LeaveTest {
  /** The first Monday at least a week from today. */
  private static Date nextMonday() {
    Date d = Date.today().addDays(7);
    while (Math.mod(Date.newInstance(1900, 1, 1).daysBetween(d), 7) != 0) {
      d = d.addDays(1);
    }
    return d;
  }

  private static HR_CheckLeave.Result check(String t, String s, String e) {
    HR_CheckLeave.Request r = new HR_CheckLeave.Request();
    r.leaveType = t;
    r.startDate = s;
    r.endDate = e;
    return HR_CheckLeave.execute(new List<HR_CheckLeave.Request>{ r })[0];
  }

  private static HR_SubmitLeave.Request submission(Date s, Date e) {
    HR_SubmitLeave.Request r = new HR_SubmitLeave.Request();
    r.leaveType = 'Annual leave';
    r.startDate = HR_LeaveRules.iso(s);
    r.endDate = HR_LeaveRules.iso(e);
    return r;
  }

  private static void assertRejected(
    String t,
    String s,
    String e,
    String expected
  ) {
    HR_CheckLeave.Result res = check(t, s, e);
    Assert.isFalse(res.isSuccess, 'Should be rejected: ' + s + ' to ' + e);
    Assert.areEqual('', res.summary, 'No summary for a rejected request');
    Assert.isTrue(
      res.errorMessage.contains(expected),
      'Unexpected reason: ' + res.errorMessage
    );
  }

  @IsTest
  static void optionsListTypesAndToday() {
    HR_LeaveOptions.Result res = HR_LeaveOptions.execute(
      new List<HR_LeaveOptions.Request>{ new HR_LeaveOptions.Request() }
    )[0];
    Assert.isTrue(
      res.today.contains(HR_LeaveRules.iso(Date.today())),
      res.today
    );
    Assert.isTrue(res.leaveTypes.contains('Annual leave'), res.leaveTypes);
  }

  @IsTest
  static void validRequestIsSummarizedAndNotSaved() {
    Date monday = nextMonday();
    HR_CheckLeave.Result res = check(
      ' annual LEAVE ',
      HR_LeaveRules.iso(monday),
      HR_LeaveRules.iso(monday.addDays(7))
    );
    Assert.isTrue(res.isSuccess, res.errorMessage);
    Assert.areEqual('Annual leave', res.checkedType, 'Type is matched');
    Assert.isTrue(res.summary.contains('6 weekdays'), res.summary);
    Assert.areEqual(0, [SELECT COUNT() FROM Task], 'Checking saves nothing');
  }

  @IsTest
  static void singleDayCountsOneWeekday() {
    String day = HR_LeaveRules.iso(nextMonday());
    HR_CheckLeave.Result res = check('Personal leave', day, day);
    Assert.isTrue(res.summary.contains('1 weekday,'), res.summary);
    Assert.isFalse(res.summary.contains(' to '), res.summary);
  }

  @IsTest
  static void invalidRequestsAreRejected() {
    Date monday = nextMonday();
    String ok = HR_LeaveRules.iso(monday);
    String past = HR_LeaveRules.iso(Date.today().addDays(-1));
    assertRejected('Sick leave', ok, ok, 'cannot be logged here');
    assertRejected(null, ok, ok, 'cannot be logged here');
    assertRejected('Annual leave', past, ok, 'in the past');
    assertRejected(
      'Annual leave',
      ok,
      HR_LeaveRules.iso(monday.addDays(-1)),
      'before the first day'
    );
    assertRejected('Annual leave', 'next week', ok, 'first day of leave');
    assertRejected('Annual leave', ok, null, 'last day of leave');
    assertRejected('Annual leave', '2027-02-30', ok, 'not a valid date');
    assertRejected('Annual leave', '2027-13-01', ok, 'not a valid date');
    assertRejected(
      'Annual leave',
      HR_LeaveRules.iso(monday.addDays(5)),
      HR_LeaveRules.iso(monday.addDays(6)),
      'only weekend days'
    );
    assertRejected(
      'Annual leave',
      ok,
      HR_LeaveRules.iso(monday.addDays(HR_LeaveRules.MAX_DAYS)),
      'up to 60 days'
    );
    String far = HR_LeaveRules.iso(
      Date.today().addDays(HR_LeaveRules.MAX_DAYS_AHEAD + 1)
    );
    assertRejected('Annual leave', far, far, 'days ahead');
  }

  @IsTest
  static void submitCreatesOpenTaskForManager() {
    User manager = newUser('manager');
    insert manager;
    User employee = newUser('employee');
    employee.ManagerId = manager.Id;
    insert employee;
    grantAccess(employee);
    Date monday = nextMonday();
    HR_SubmitLeave.Result res;
    System.runAs(employee) {
      Test.startTest();
      res = HR_SubmitLeave.execute(
        new List<HR_SubmitLeave.Request>{
          submission(monday, monday.addDays(4))
        }
      )[0];
      Test.stopTest();
    }
    Assert.isTrue(res.isSuccess, res.message);
    Assert.isTrue(res.message.contains('not yet approved'), res.message);
    Task t = [
      SELECT OwnerId, CreatedById, ActivityDate, IsClosed, Description
      FROM Task
      WHERE Id = :res.taskId
    ];
    Assert.areEqual(manager.Id, t.OwnerId, 'Assigned to the manager');
    Assert.areEqual(employee.Id, t.CreatedById, 'Logged by the employee');
    Assert.areEqual(monday, t.ActivityDate, 'Due on the first day');
    Assert.isFalse(t.IsClosed, 'Left open for a decision');
    Assert.isTrue(t.Description.contains('5 weekdays'), t.Description);
  }

  @IsTest
  static void submitWithoutManagerSaysSo() {
    User employee = newUser('nomanager');
    insert employee;
    grantAccess(employee);
    Date monday = nextMonday();
    System.runAs(employee) {
      HR_SubmitLeave.Result res = HR_SubmitLeave.execute(
        new List<HR_SubmitLeave.Request>{ submission(monday, monday) }
      )[0];
      Assert.isTrue(res.isSuccess, res.message);
      Assert.isTrue(res.message.contains('no manager set'), res.message);
      Assert.areEqual(
        employee.Id,
        [SELECT OwnerId FROM Task WHERE Id = :res.taskId].OwnerId,
        'Falls back to the employee'
      );
    }
  }

  @IsTest
  static void submitRejectsInvalidAndKeepsValid() {
    Date monday = nextMonday();
    List<HR_SubmitLeave.Result> res = HR_SubmitLeave.execute(
      new List<HR_SubmitLeave.Request>{
        submission(monday, monday.addDays(-3)),
        submission(monday, monday)
      }
    );
    Assert.isFalse(res[0].isSuccess, 'Invalid request is not logged');
    Assert.isTrue(res[0].message.contains('not logged'), res[0].message);
    Assert.areEqual('', res[0].taskId, 'No Task for the invalid request');
    Assert.isTrue(res[1].isSuccess, res[1].message);
    Assert.areEqual(1, [SELECT COUNT() FROM Task], 'Only one Task');
  }

  private static User newUser(String alias) {
    String unique = alias + Crypto.getRandomInteger() + '@hrleave.example.com';
    return new User(
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name = 'Minimum Access - Salesforce'
      ]
      .Id,
      Username = unique,
      Email = unique,
      Alias = alias.left(8),
      LastName = 'Test ' + alias,
      TimeZoneSidKey = 'Europe/London',
      LocaleSidKey = 'en_GB',
      LanguageLocaleKey = 'en_US',
      EmailEncodingKey = 'UTF-8'
    );
  }

  private static void grantAccess(User u) {
    System.runAs(new User(Id = UserInfo.getUserId())) {
      insert new PermissionSetAssignment(
        AssigneeId = u.Id,
        PermissionSetId = [
          SELECT Id
          FROM PermissionSet
          WHERE Name = 'HR_Policy_Leave_Access'
        ]
        .Id
      );
    }
  }
}
