/**
 * Tests the draft rules and saving a draft.
 */
@IsTest
private class PR_OutreachTest {
  private static final Integer BULK_SIZE = 251;
  private static final String SUBJECT = 'Quick question';
  private static final String BODY = 'Hello Dana,\n\nShall we talk?\n\nSam';

  private static PR_CheckDraft.Result check(Id recordId, String draftText) {
    PR_CheckDraft.Request request = new PR_CheckDraft.Request();
    request.recordId = recordId;
    request.draftText = draftText;
    return PR_CheckDraft.execute(new List<PR_CheckDraft.Request>{ request })[0];
  }

  private static PR_SaveDraft.Request buildRequest(
    String recordId,
    String body
  ) {
    PR_SaveDraft.Request request = new PR_SaveDraft.Request();
    request.recordId = recordId;
    request.emailSubject = SUBJECT;
    request.emailBody = body;
    return request;
  }

  private static PR_SaveDraft.Result save(String recordId, String body) {
    return PR_SaveDraft.execute(
      new List<PR_SaveDraft.Request>{ buildRequest(recordId, body) }
    )[0];
  }

  private static void assertRefused(PR_SaveDraft.Result result, String reason) {
    Assert.isFalse(result.isSuccess, 'The save must be refused');
    Assert.areEqual('none', result.confirmation, 'No confirmation');
    Assert.isTrue(
      result.errorMessage.startsWith('Nothing was saved.') &&
      result.errorMessage.contains(reason),
      'Expected "' + reason + '" in: ' + result.errorMessage
    );
    Assert.areEqual(0, [SELECT COUNT() FROM Task], 'No task was created');
  }

  private static void assertDraftRefused(String draftText, String reason) {
    System.runAs(PR_TestData.createSeller()) {
      Contact person = PR_TestData.createContact(null);
      Test.startTest();
      PR_CheckDraft.Result result = check(person.Id, draftText);
      Test.stopTest();
      Assert.isFalse(result.isSuccess, 'The draft must be refused');
      Assert.areEqual('none', result.emailBody, 'A refused draft is not shown');
      Assert.isTrue(
        result.errorMessage.contains(reason),
        'Expected "' + reason + '" in: ' + result.errorMessage
      );
    }
  }

  @IsTest
  static void shouldSplitDraft_WhenItPassesTheRules() {
    System.runAs(PR_TestData.createSeller()) {
      Contact person = PR_TestData.createContact(null);
      Test.startTest();
      PR_CheckDraft.Result result = check(
        person.Id,
        '**Subject: ' + SUBJECT + '**\r\n\r\n' + BODY
      );
      Test.stopTest();
      Assert.isTrue(result.isSuccess, result.errorMessage);
      Assert.areEqual(SUBJECT, result.emailSubject, 'Subject without markup');
      Assert.areEqual(BODY, result.emailBody, 'Text without the subject line');
      Assert.areEqual(0, [SELECT COUNT() FROM Task], 'Checking saves nothing');
    }
  }

  @IsTest
  static void shouldRefuseDraft_WhenSubjectLineIsMissing() {
    assertDraftRefused(BODY, 'no subject or no text');
  }

  @IsTest
  static void shouldRefuseDraft_WhenTextIsNull() {
    assertDraftRefused(null, 'no subject or no text');
  }

  @IsTest
  static void shouldRefuseDraft_WhenPlaceholderIsLeft() {
    assertDraftRefused('Subject: Hi\n\nHello [Name]', 'square brackets');
  }

  @IsTest
  static void shouldRefuseDraft_WhenTooLong() {
    assertDraftRefused(
      'Subject: Hi\n\n' + 'x'.repeat(PR_OutreachRules.MAX_BODY_LENGTH + 1),
      'too long'
    );
  }

  @IsTest
  static void shouldRefuseDraft_WhenOpenCaseIsMentioned() {
    System.runAs(PR_TestData.createSeller()) {
      Account company = PR_TestData.createAccount();
      Contact person = PR_TestData.createContact(company.Id);
      PR_TestData.createCase(company.Id, 'Meter is broken');
      Test.startTest();
      PR_CheckDraft.Result result = check(
        person.Id,
        'Subject: Hi\n\nI heard your METER IS BROKEN.'
      );
      Test.stopTest();
      Assert.isFalse(result.isSuccess, 'Case details must stay out');
      Assert.isTrue(
        result.errorMessage.contains('open support case'),
        result.errorMessage
      );
    }
  }

  @IsTest
  static void shouldRefuseDraft_WhenDealIsNamed() {
    System.runAs(PR_TestData.createSeller()) {
      Account company = PR_TestData.createAccount();
      Contact person = PR_TestData.createContact(company.Id);
      insert PR_TestData.buildDeal(
        company.Id,
        'Q4 rescue plan',
        'Prospecting',
        9
      );
      Test.startTest();
      PR_CheckDraft.Result result = check(
        person.Id,
        'Subject: Hi\n\nAbout the Q4 Rescue Plan.'
      );
      Test.stopTest();
      Assert.isFalse(result.isSuccess, 'Deal names must stay out');
      Assert.isTrue(
        result.errorMessage.contains('name of a deal'),
        result.errorMessage
      );
    }
  }

  @IsTest
  static void shouldSaveOpenTask_WhenDraftIsConfirmed() {
    System.runAs(PR_TestData.createSeller()) {
      Account company = PR_TestData.createAccount();
      Contact person = PR_TestData.buildContact(company.Id, 'Nocall');
      person.DoNotCall = true;
      PR_TestData.insertContacts(new List<Contact>{ person });
      Test.startTest();
      PR_SaveDraft.Result result = save(person.Id, BODY);
      Integer emailsSent = Limits.getEmailInvocations();
      Test.stopTest();
      Assert.isTrue(result.isSuccess, result.errorMessage);
      Assert.areEqual(
        'Saved as an open task for Dana Nocall, assigned to you. No email was sent.',
        result.confirmation,
        'The confirmation says what happened'
      );
      Task saved = [
        SELECT WhoId, WhatId, OwnerId, Subject, Description, IsClosed
        FROM Task
        WHERE Id = :result.taskId
      ];
      Assert.areEqual(person.Id, saved.WhoId, 'Saved on the contact');
      Assert.areEqual(company.Id, saved.WhatId, 'Linked to the account');
      Assert.areEqual(
        UserInfo.getUserId(),
        saved.OwnerId,
        'Owned by the seller'
      );
      Assert.areEqual(
        'Outreach draft: ' + SUBJECT,
        saved.Subject,
        'Marked as a draft'
      );
      Assert.isTrue(
        saved.Description.startsWith('DRAFT, NOT SENT'),
        'Clearly not sent'
      );
      Assert.isTrue(
        saved.Description.contains('Marked Do Not Call'),
        'Keeps the warning'
      );
      Assert.isTrue(saved.Description.endsWith(BODY), 'Keeps the exact text');
      Assert.isFalse(saved.IsClosed, 'Left open for the seller');
      Assert.areEqual(0, emailsSent, 'No email is sent');
    }
  }

  @IsTest
  static void shouldSaveOnLead_WhenPersonIsLead() {
    System.runAs(PR_TestData.createSeller()) {
      Lead prospect = PR_TestData.buildLead('Savelead');
      insert prospect;
      Test.startTest();
      PR_SaveDraft.Result result = save(prospect.Id, BODY);
      Test.stopTest();
      Assert.isTrue(result.isSuccess, result.errorMessage);
      Assert.areEqual(
        prospect.Id,
        [SELECT WhoId FROM Task WHERE Id = :result.taskId].WhoId,
        'Saved on the lead'
      );
    }
  }

  @IsTest
  static void shouldRefuseSave_WhenPersonOptedOutAfterDrafting() {
    System.runAs(PR_TestData.createSeller()) {
      Contact person = PR_TestData.createContact(null);
      Assert.isTrue(
        check(person.Id, 'Subject: Hi\n\n' + BODY).isSuccess,
        'Allowed while drafting'
      );
      update new Contact(Id = person.Id, HasOptedOutOfEmail = true);
      Test.startTest();
      PR_SaveDraft.Result result = save(person.Id, BODY);
      Test.stopTest();
      assertRefused(result, 'opted out of email');
    }
  }

  @IsTest
  static void shouldRefuseSave_WhenOptOutCannotBeRead() {
    System.runAs(PR_TestData.createUser('Standard User', false)) {
      Contact person = PR_TestData.createContact(null);
      // Only meaningful where the profile itself hides the field.
      Boolean isHidden = !Schema.sObjectType.Contact.fields.HasOptedOutOfEmail.isAccessible();
      Test.startTest();
      PR_SaveDraft.Result result = save(person.Id, BODY);
      Test.stopTest();
      if (isHidden) {
        assertRefused(result, 'could not be read with your access');
      } else {
        Assert.isTrue(result.isSuccess, result.errorMessage);
      }
    }
  }

  @IsTest
  static void shouldBlockEmail_WhenOptOutIsUnknown() {
    PR_PersonSelector.Person person = new PR_PersonSelector.Person();
    person.name = 'Dana Unknown';
    Test.startTest();
    String emailBlock = PR_OutreachRules.getEmailBlock(person);
    Test.stopTest();
    Assert.isTrue(emailBlock.contains('could not be read'), emailBlock);
    Assert.isTrue(
      person.describePreferences().contains('could not be read'),
      'The brief says so too'
    );
  }

  @IsTest
  static void shouldRefuseSave_WhenRecordIsAccount() {
    System.runAs(PR_TestData.createSeller()) {
      Account company = PR_TestData.createAccount();
      Test.startTest();
      PR_SaveDraft.Result result = save(company.Id, BODY);
      Test.stopTest();
      assertRefused(result, 'was not found');
    }
  }

  @IsTest
  static void shouldRefuseSave_WhenUserHasNoAccess() {
    Contact person = PR_TestData.createContact(null);
    System.runAs(PR_TestData.createUser('Minimum Access - Salesforce', false)) {
      Test.startTest();
      PR_SaveDraft.Result result = save(person.Id, BODY);
      Test.stopTest();
      assertRefused(result, 'was not found');
    }
  }

  @IsTest
  static void shouldRefuseSecondSave_WhenDraftIsTheSame() {
    System.runAs(PR_TestData.createSeller()) {
      Contact person = PR_TestData.createContact(null);
      Assert.isTrue(save(person.Id, BODY).isSuccess, 'The first save works');
      Test.startTest();
      PR_SaveDraft.Result result = save(person.Id, BODY);
      Test.stopTest();
      Assert.isFalse(result.isSuccess, 'The same draft is not saved twice');
      Assert.isTrue(
        result.errorMessage.contains('already saved'),
        result.errorMessage
      );
      Assert.areEqual(1, [SELECT COUNT() FROM Task], 'Still one task');
    }
  }

  @IsTest
  static void shouldSaveAgain_WhenDraftWasChanged() {
    System.runAs(PR_TestData.createSeller()) {
      Contact person = PR_TestData.createContact(null);
      Assert.isTrue(save(person.Id, BODY).isSuccess, 'The first save works');
      Test.startTest();
      PR_SaveDraft.Result result = save(person.Id, BODY + ' Seller');
      Test.stopTest();
      Assert.isTrue(result.isSuccess, result.errorMessage);
      Assert.areEqual(
        2,
        [SELECT COUNT() FROM Task],
        'A new text is a new draft'
      );
    }
  }

  @IsTest
  static void shouldSaveValidDraftsOnly_WhenCalledInBulk() {
    System.runAs(PR_TestData.createSeller()) {
      List<Contact> people = new List<Contact>();
      for (Integer i = 0; i < BULK_SIZE; i++) {
        people.add(PR_TestData.buildContact(null, 'Bulk' + i));
      }
      people[0].HasOptedOutOfEmail = true;
      PR_TestData.insertContacts(people);
      List<PR_SaveDraft.Request> requests = new List<PR_SaveDraft.Request>();
      for (Contact person : people) {
        requests.add(buildRequest(person.Id, BODY));
      }
      Test.startTest();
      List<PR_SaveDraft.Result> results = PR_SaveDraft.execute(requests);
      Test.stopTest();
      Assert.isFalse(results[0].isSuccess, 'The opted-out contact is refused');
      Assert.areEqual(
        BULK_SIZE - 1,
        [SELECT COUNT() FROM Task],
        'Everyone else gets one task'
      );
    }
  }

  @IsTest
  static void shouldCheckEveryDraft_WhenCalledInBulk() {
    System.runAs(PR_TestData.createSeller()) {
      Contact person = PR_TestData.createContact(null);
      List<PR_CheckDraft.Request> requests = new List<PR_CheckDraft.Request>();
      for (Integer i = 0; i < BULK_SIZE; i++) {
        PR_CheckDraft.Request request = new PR_CheckDraft.Request();
        request.recordId = person.Id;
        request.draftText = 'Subject: Hi ' + i + '\n\n' + BODY;
        requests.add(request);
      }
      Test.startTest();
      List<PR_CheckDraft.Result> results = PR_CheckDraft.execute(requests);
      Test.stopTest();
      for (Integer i = 0; i < BULK_SIZE; i++) {
        Assert.areEqual('Hi ' + i, results[i].emailSubject, 'Result ' + i);
      }
    }
  }

  @IsTest
  static void shouldAllowTasks_WhenOnlyThePermissionSetGrantsThem() {
    User limitedUser = PR_TestData.createUser(
      'Minimum Access - Salesforce',
      true
    );
    System.runAs(limitedUser) {
      Test.startTest();
      insert as user new Task(
        Subject = SUBJECT,
        Description = BODY,
        ActivityDate = Date.today()
      );
      Test.stopTest();
      Assert.areEqual(1, [SELECT COUNT() FROM Task], 'The task is saved');
    }
  }
}
