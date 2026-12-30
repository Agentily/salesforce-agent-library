@IsTest
private class AA_UserAccessTest {
  private static AA_UserAccess.Result run(
    String who,
    String obj,
    String field
  ) {
    AA_UserAccess.Request r = new AA_UserAccess.Request();
    r.userText = who;
    r.objectName = obj;
    r.fieldName = field;
    return AA_UserAccess.execute(new List<AA_UserAccess.Request>{ r })[0];
  }

  private static User makeUser(String suffix, String lastName) {
    return new User(
      FirstName = 'Sample',
      LastName = lastName,
      Alias = 'aa' + suffix,
      Email = 'aa.' + suffix + '@example.com',
      Username = 'aa.' +
        suffix +
        '.' +
        UserInfo.getOrganizationId() +
        '@example.com',
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name IN ('Chatter Free User', 'Standard User')
        ORDER BY Name
        LIMIT 1
      ]
      .Id,
      TimeZoneSidKey = 'GMT',
      LocaleSidKey = 'en_US',
      LanguageLocaleKey = 'en_US',
      EmailEncodingKey = 'UTF-8'
    );
  }

  @IsTest
  static void overviewShowsProfileAndPowersWithSource() {
    AA_UserAccess.Result res = run(UserInfo.getUserId(), null, null);
    Assert.isTrue(res.isSuccess, '' + res.errorMessage);
    Assert.isTrue(res.accessSummary.contains(UserInfo.getUserName()));
    Assert.isTrue(
      res.accessSummary.contains('Manage Users - from '),
      res.accessSummary
    );
  }

  @IsTest
  static void objectAndFieldAccessAreExplained() {
    AA_UserAccess.Result res = run(
      UserInfo.getUserName(),
      'Account',
      'Industry'
    );
    Assert.isTrue(res.isSuccess, '' + res.errorMessage);
    Assert.isTrue(res.accessSummary.contains('OBJECT: '));
    Assert.isTrue(res.accessSummary.contains('- Read: '));
    Assert.isTrue(res.accessSummary.contains('- Field edit: '));
    Assert.isTrue(res.accessSummary.contains('sharing'));
  }

  @IsTest
  static void requiredFieldHasNoFieldPermissions() {
    AA_UserAccess.Result res = run(UserInfo.getUserId(), 'Account', 'Name');
    Assert.isTrue(
      res.accessSummary.contains('cannot be set'),
      res.accessSummary
    );
  }

  @IsTest
  static void otherUsersAccessIsNotMixedWithYours() {
    User u = makeUser('one', 'Aaonlyuser');
    insert u;
    AA_UserAccess.Result res = run('Aaonlyuser', 'Account', null);
    Assert.isTrue(res.isSuccess, '' + res.errorMessage);
    Assert.isTrue(
      res.accessSummary.contains('- Read: no permission found'),
      res.accessSummary
    );
    Assert.isFalse(res.accessSummary.contains('Modify All Data'));
  }

  @IsTest
  static void severalMatchesAskWhichOne() {
    insert new List<User>{
      makeUser('two', 'Aasharedname'),
      makeUser('three', 'Aasharedname')
    };
    AA_UserAccess.Result res = run('Aasharedname', null, null);
    Assert.isFalse(res.isSuccess);
    Assert.isTrue(res.errorMessage.contains('More than one user'));
    Assert.areEqual('', res.accessSummary);
  }

  @IsTest
  static void badInputIsExplained() {
    Assert.isTrue(run('', null, null).errorMessage.contains('which user'));
    Assert.isTrue(
      run('zz no such person', null, null)
        .errorMessage.contains('No user found')
    );
    String me = UserInfo.getUserId();
    Assert.isTrue(
      run(me, 'NoSuchObj', null).errorMessage.contains('No object')
    );
    Assert.isTrue(
      run(me, 'Account', 'NoSuchField').errorMessage.contains('No field')
    );
    Assert.isTrue(
      run(me, null, 'Industry').errorMessage.contains('which object')
    );
  }

  @IsTest
  static void wildcardDoesNotListEveryone() {
    Assert.isTrue(run('%%', null, null).errorMessage.contains('No user found'));
  }

  @IsTest
  static void partOfANameWithAnApostropheIsFound() {
    insert makeUser('apos', 'O\'Zyxwtest');
    AA_UserAccess.Result res = run('O\'Zyxw', null, null);
    Assert.isTrue(res.isSuccess, '' + res.errorMessage);
    Assert.isTrue(res.accessSummary.contains('O\'Zyxwtest'), res.accessSummary);
  }

  @IsTest
  static void nonAdminIsRefusedByEveryAction() {
    User u = makeUser('four', 'Aanonadmin');
    insert u;
    System.runAs(u) {
      AA_UserAccess.Result res = run(u.Id, null, null);
      Assert.isFalse(res.isSuccess);
      Assert.isTrue(
        res.errorMessage.contains('Manage Users'),
        res.errorMessage
      );
      Assert.areEqual('', res.accessSummary);

      AA_RiskyAccess.Result risk = AA_RiskyAccess.execute(
        new List<AA_RiskyAccess.Request>{ new AA_RiskyAccess.Request() }
      )[0];
      Assert.isFalse(risk.isSuccess);
      Assert.areEqual('', risk.riskSummary);

      AA_UnusedFields.Request f = new AA_UnusedFields.Request();
      f.objectName = 'Account';
      AA_UnusedFields.Result fields = AA_UnusedFields.execute(
        new List<AA_UnusedFields.Request>{ f }
      )[0];
      Assert.isFalse(fields.isSuccess);
      Assert.isTrue(fields.errorMessage.contains('Customize Application'));
    }
  }
}
