/** Tests who can use the actions, and what the permission sets do not allow. */
@IsTest
private class DR_AccessTest {
  @TestSetup
  static void setUp() {
    DR_TestData.createAll();
  }

  private static DR_GetPartner.Result getPartner(String contactId) {
    DR_GetPartner.Request request = new DR_GetPartner.Request();
    request.contactId = contactId;
    return DR_GetPartner.execute(new List<DR_GetPartner.Request>{ request })[0];
  }

  private static void assertRefusedEverywhere(
    String contactId,
    String expected
  ) {
    DR_CheckDeal.Request request = DR_TestData.buildCheck(contactId);
    Assert.areEqual(expected, getPartner(contactId).errorMessage, 'Partner');
    Assert.areEqual(expected, DR_TestData.check(request).errorMessage, 'Check');
    Assert.areEqual(
      'Nothing was saved. ' + expected,
      DR_TestData.submit(DR_TestData.buildSubmit(request, '')).errorMessage,
      'Submit'
    );
    Assert.areEqual(
      expected,
      DR_TestData.showMine(contactId, 'all').errorMessage,
      'Status'
    );
  }

  @IsTest
  static void shouldRefuse_WhenPartnerIsNoLongerActive() {
    DR_TestData.useFixedSettings();
    Contact person = DR_TestData.getContact(DR_TestData.PARTNER);
    DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Approved'
    );
    update new Account(Id = person.AccountId, DR_Active_Partner__c = false);
    System.runAs(DR_TestData.getAgent()) {
      assertRefusedEverywhere(person.Id, DR_Partners.NOT_ACTIVE);
    }
  }

  @IsTest
  static void shouldRefuseWithoutQuery_WhenIdIsNotAContact() {
    DR_TestData.useFixedSettings();
    List<String> wrongIds = new List<String>{
      null,
      '',
      'None',
      'x\' OR Id != null',
      UserInfo.getUserId()
    };
    System.runAs(DR_TestData.createUser('Outsider Example', null)) {
      for (String wrongId : wrongIds) {
        Integer queriesBefore = Limits.getQueries();
        assertRefusedEverywhere(wrongId, DR_Partners.NOT_ACTIVE);
        Assert.areEqual(
          queriesBefore,
          Limits.getQueries(),
          'No query for ' + wrongId
        );
      }
    }
  }

  @IsTest
  static void shouldExplainPlainly_WhenUserHasNoAccess() {
    DR_TestData.useFixedSettings();
    Id contactId = DR_TestData.getContact(DR_TestData.PARTNER).Id;
    System.runAs(DR_TestData.createUser('Outsider Example', null)) {
      assertRefusedEverywhere(contactId, DR_Rules.UNAVAILABLE);
    }
  }

  @IsTest
  static void shouldNotReadReviewNote_WhenUserIsAgent() {
    DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Submitted'
    );
    System.runAs(DR_TestData.getAgent()) {
      try {
        List<DR_Deal_Registration__c> found = [
          SELECT Channel_Review_Note__c
          FROM DR_Deal_Registration__c
          WITH USER_MODE
        ];
        Assert.fail('The note must be hidden, but found ' + found.size());
      } catch (QueryException expected) {
        Assert.isTrue(
          expected.getInaccessibleFields()
            .get('DR_Deal_Registration__c')
            .contains('Channel_Review_Note__c'),
          'Only the note is refused'
        );
      }
    }
  }

  @IsTest
  static void shouldNotApprove_WhenUserIsAgent() {
    DR_Deal_Registration__c registration = DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Submitted'
    );
    System.runAs(DR_TestData.getAgent()) {
      try {
        Database.update(
          new DR_Deal_Registration__c(
            Id = registration.Id,
            Status__c = 'Approved'
          ),
          AccessLevel.USER_MODE
        );
        Assert.fail('The agent permission set must not allow this');
      } catch (Exception expected) {
        Assert.areEqual(
          'Submitted',
          DR_TestData.getRegistration(registration.Id).Status__c,
          'The status is the same'
        );
      }
    }
  }

  @IsTest
  static void shouldDecide_WhenUserIsInChannelTeam() {
    DR_TestData.useFixedSettings();
    DR_Deal_Registration__c registration = DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Needs Review'
    );
    User reviewer;
    System.runAs(new User(Id = UserInfo.getUserId())) {
      reviewer = DR_TestData.createUser(
        'Reviewer Example',
        DR_TestData.CHANNEL_ACCESS
      );
    }
    insert new DR_Deal_Registration__Share(
      ParentId = registration.Id,
      UserOrGroupId = reviewer.Id,
      AccessLevel = 'Edit'
    );
    System.runAs(reviewer) {
      Database.update(
        new DR_Deal_Registration__c(
          Id = registration.Id,
          Status__c = 'Approved',
          Partner_Decision_Reason__c = 'Complete.',
          Reviewer__c = reviewer.Id
        ),
        AccessLevel.USER_MODE
      );
    }
    registration = DR_TestData.getRegistration(registration.Id);
    Assert.areEqual('Approved', registration.Status__c, 'A person decided');
    Assert.areEqual(
      Date.today().addDays(60),
      registration.Expiry_Date__c,
      'Dated from the setting'
    );
  }

  @IsTest
  static void shouldExplainPlainlyAndUndo_WhenUserMayNotSave() {
    DR_TestData.useFixedSettings();
    User reader;
    Contact person;
    System.runAs(new User(Id = UserInfo.getUserId())) {
      reader = DR_TestData.createUser(
        'Reader Example',
        DR_TestData.CHANNEL_ACCESS
      );
      person = DR_TestData.createPartner('Test Partner Three', reader.Id, true);
    }
    DR_CheckDeal.Request request = DR_TestData.buildCheck(person.Id);
    String summary;
    System.runAs(DR_TestData.getAgent()) {
      request.contactId = DR_TestData.getContact(DR_TestData.PARTNER).Id;
      summary = DR_TestData.check(request).summary;
      request.contactId = person.Id;
    }
    Integer locksBefore = [SELECT COUNT() FROM DR_Lock__c];
    System.runAs(reader) {
      DR_SubmitDeal.Result result = DR_TestData.submit(
        DR_TestData.buildSubmit(request, summary)
      );
      Assert.areEqual(
        'Nothing was saved. ' + DR_Rules.UNAVAILABLE,
        result.errorMessage,
        'No system error is shown'
      );
    }
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM DR_Deal_Registration__c],
      'Nothing is saved'
    );
    Assert.areEqual(
      locksBefore,
      [SELECT COUNT() FROM DR_Lock__c],
      'Everything is undone'
    );
  }
}
