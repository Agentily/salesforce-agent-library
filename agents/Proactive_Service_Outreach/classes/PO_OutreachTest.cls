/** Tests preparing updates, and saving them after a yes. */
@IsTest
private class PO_OutreachTest {
  @TestSetup
  static void createUsers() {
    PO_TestData.createRunner();
  }

  private static void assertHas(String text, String expected) {
    Assert.isTrue(
      text.contains(expected),
      expected + ' is missing in: ' + text
    );
  }

  private static List<Contact> createThreeCustomers() {
    List<Contact> people = PO_TestData.createContacts(
      new List<String>{ 'Ash', 'Birch', 'Cedar' }
    );
    PO_TestData.createKeywordCases(people);
    return people;
  }

  private static List<PO_Outreach__c> getSaved() {
    return [
      SELECT
        Contact__c,
        Status__c,
        Skip_Reason__c,
        Draft_Subject__c,
        Draft_Message__c,
        Inclusion_Reason__c
      FROM PO_Outreach__c
      ORDER BY Contact__r.Name, Outreach_Key__c
    ];
  }

  @IsTest
  static void shouldShowOnlyApprovedWording_WhenPreparing() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      createThreeCustomers();
      PO_PrepareUpdates.Result result = PO_TestData.prepare('all', '');
      Assert.isTrue(result.isSuccess, result.errorMessage);
      assertHas(
        result.proposal,
        'Subject: ' +
          PO_TestData.SUBJECT +
          '\n\nMessage, the same for every customer:\n\n' +
          PO_TestData.WORDING +
          '\n\nDrafts for 3 customers:\n- Ash'
      );
      Assert.isFalse(
        result.proposal.contains(PO_TestData.SECRET),
        'The internal summary must stay internal'
      );
      Assert.areEqual(0, getSaved().size(), 'Preparing saves nothing');
    }
  }

  @IsTest
  static void shouldUseNeutralSubject_WhenNoneIsApproved() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      issue.Wording_Approved__c = false;
      issue.Customer_Subject__c = null;
      update issue;
      issue.Wording_Approved__c = true;
      update issue;
      createThreeCustomers();
      assertHas(
        PO_TestData.prepare(null, null).proposal,
        'Subject: Service update\n'
      );
    }
  }

  @IsTest
  static void shouldTakeChosenCustomers_WhenNumbersAndNamesAreGiven() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      List<Contact> people = createThreeCustomers();
      Assert.areEqual(
        people[0].Id + ';' + people[2].Id,
        PO_TestData.prepare('1; cedar', 'none').contactIds,
        'Number 1 and a name'
      );
    }
  }

  @IsTest
  static void shouldLeaveOutCustomers_WhenAsked() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      List<Contact> people = createThreeCustomers();
      Assert.areEqual(
        people[2].Id,
        PO_TestData.prepare('All', '#1-2').contactIds,
        'A range is left out'
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenNumberIsNotInTheList() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      createThreeCustomers();
      assertHas(
        PO_TestData.prepare('2-4', '').errorMessage,
        'The list has numbers 1 to 3.'
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenCustomerIsNotAffected() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      createThreeCustomers();
      PO_TestData.createContact('Dogwood');
      assertHas(
        PO_TestData.prepare('Dogwood', '').errorMessage,
        '"Dogwood" is not in the list of affected customers'
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenNameFitsSeveralCustomers() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      createThreeCustomers();
      assertHas(
        PO_TestData.prepare('Alder Example', '').errorMessage,
        'fits more than one customer'
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenEveryoneIsLeftOut() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      createThreeCustomers();
      Assert.areEqual(
        'No customer is left to write to.',
        PO_TestData.prepare('1', '1').errorMessage,
        'Nobody is left'
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenNobodyIsAffected() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      assertHas(
        PO_TestData.prepare('all', '').errorMessage,
        'No affected customers were found.'
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenWordingIsNotApproved() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      issue.Wording_Approved__c = false;
      update issue;
      createThreeCustomers();
      PO_PrepareUpdates.Result result = PO_TestData.prepare('all', '');
      assertHas(result.errorMessage, 'no approved customer wording');
      Assert.areEqual('', result.proposal, 'No text to show');
    }
  }

  @IsTest
  static void shouldRefuse_WhenApprovedWordingIsEmpty() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      issue.Wording_Approved__c = false;
      issue.Customer_Wording__c = null;
      update issue;
      issue.Wording_Approved__c = true;
      update issue;
      assertHas(
        PO_TestData.prepare('all', '').errorMessage,
        'no approved customer wording'
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenIssueIsResolved() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      issue.Status__c = 'Resolved';
      update issue;
      assertHas(PO_TestData.prepare('all', '').errorMessage, 'not active');
    }
  }

  @IsTest
  static void shouldSaveExactDraft_WhenConfirmed() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      List<Contact> people = createThreeCustomers();
      Integer emailsBefore = Limits.getEmailInvocations();
      PO_SaveUpdates.Result result = PO_TestData.save(
        PO_TestData.prepare('Birch', '')
      );
      Assert.areEqual(
        'Saved 1 draft for review for the issue "' +
          PO_TestData.ISSUE_TITLE +
          '". Nothing was sent.',
        result.message,
        result.errorMessage
      );
      List<PO_Outreach__c> saved = getSaved();
      Assert.areEqual(1, saved.size(), 'Only the chosen customer');
      Assert.areEqual(people[1].Id, saved[0].Contact__c, 'Birch');
      Assert.areEqual('Prepared', saved[0].Status__c, 'Waits for review');
      Assert.areEqual(
        PO_TestData.WORDING,
        saved[0].Draft_Message__c.replace('\r\n', '\n'),
        'Approved wording, unchanged'
      );
      Assert.areEqual(
        PO_TestData.SUBJECT,
        saved[0].Draft_Subject__c,
        'Subject'
      );
      assertHas(saved[0].Inclusion_Reason__c, 'has "sign-in" in its subject');
      Assert.areEqual(
        emailsBefore,
        Limits.getEmailInvocations(),
        'Nothing is sent'
      );
    }
  }

  @IsTest
  static void shouldRecordSkips_WhenOptedOutOrWithoutEmail() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      List<Contact> people = createThreeCustomers();
      PO_TestData.updateContacts(
        new List<Contact>{
          new Contact(Id = people[0].Id, HasOptedOutOfEmail = true),
          new Contact(Id = people[1].Id, Email = null)
        }
      );
      PO_PrepareUpdates.Result shown = PO_TestData.prepare('all', '');
      assertHas(shown.proposal, 'Drafts for 1 customer:\n- Cedar');
      assertHas(
        shown.proposal,
        'Skipped, no draft, for 2 customers:\n- Ash (Alder Example Ltd): opted out of email\n- Birch (Alder Example Ltd): no email address'
      );
      assertHas(PO_TestData.save(shown).message, 'Saved 1 draft for review');
      List<PO_Outreach__c> saved = getSaved();
      Assert.areEqual(3, saved.size(), 'One draft and two skips');
      Assert.areEqual('Skipped', saved[0].Status__c, 'Ash');
      Assert.areEqual('Opted out of email', saved[0].Skip_Reason__c, 'Ash');
      Assert.isNull(saved[0].Draft_Message__c, 'No draft for Ash');
      Assert.areEqual('No email address', saved[1].Skip_Reason__c, 'Birch');
    }
  }

  @IsTest
  static void shouldRefuse_WhenEveryoneOptedOut() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      List<Contact> people = createThreeCustomers();
      for (Contact person : people) {
        person.HasOptedOutOfEmail = true;
      }
      PO_TestData.updateContacts(people);
      Assert.areEqual(
        'There is nobody to prepare an update for. Of 3 chosen customers, 3 opted out of email or had no email address.',
        PO_TestData.prepare('all', '').errorMessage,
        'All opted out'
      );
    }
  }

  @IsTest
  static void shouldNotPrepareTwice_WhenDraftExists() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      createThreeCustomers();
      PO_TestData.save(PO_TestData.prepare('1-2', ''));
      PO_PrepareUpdates.Result second = PO_TestData.prepare('all', '');
      assertHas(second.proposal, 'Drafts for 1 customer:\n- Cedar');
      assertHas(
        second.notes,
        'Not in this batch (already has an update prepared): 2.'
      );
      PO_TestData.save(second);
      Assert.areEqual(
        'There is nobody to prepare an update for. Of 3 chosen customers, 3 already had an update prepared.',
        PO_TestData.prepare('all', '').errorMessage,
        'Everyone has a draft'
      );
      Assert.areEqual(3, getSaved().size(), 'One each');
    }
  }

  @IsTest
  static void shouldSaveOnce_WhenSameYesArrivesTwice() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      createThreeCustomers();
      PO_SaveUpdates.Request request = PO_TestData.toSaveRequest(
        PO_TestData.prepare('all', '')
      );
      List<PO_SaveUpdates.Result> results = PO_SaveUpdates.execute(
        new List<PO_SaveUpdates.Request>{ request, request }
      );
      Assert.isTrue(results[0].isSuccess, results[0].errorMessage);
      assertHas(results[1].errorMessage, 'prepared them already');
      Assert.areEqual(3, getSaved().size(), 'The key is unique');
    }
  }

  @IsTest
  static void shouldPrepareLater_WhenCustomerOptsInAgain() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      List<Contact> people = createThreeCustomers();
      PO_TestData.setOptOut(people[0], true);
      PO_TestData.save(PO_TestData.prepare('1-2', ''));
      assertHas(
        PO_TestData.prepare('all', '').notes,
        'skipped before and still can not be emailed): 1.'
      );
      PO_TestData.setOptOut(people[0], false);
      PO_TestData.save(PO_TestData.prepare('1', ''));
      String shown = PO_TestData.getStatus(PO_TestData.ISSUE_TITLE)
        .statusReport;
      assertHas(shown, 'Prepared: 2');
      Assert.isFalse(shown.contains('Skipped'), 'The draft replaces the skip');
    }
  }

  @IsTest
  static void shouldHoldBatchLimit_WhenThereAreMoreCustomers() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      PO_TestData.createMatchingCustomers(51);
      PO_PrepareUpdates.Result shown = PO_TestData.prepare('all', '');
      assertHas(shown.proposal, 'Drafts for 50 customers:');
      assertHas(shown.notes, 'because one batch holds 50 drafts): 1.');
      assertHas(PO_TestData.save(shown).message, 'Saved 50 drafts');
      assertHas(
        PO_TestData.prepare('all', '').proposal,
        'Drafts for 1 customer:\n- Bulk 1050'
      );
    }
  }

  @IsTest
  static void shouldReachLaterCustomers_WhenManyOptedOut() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      List<Contact> people = createThreeCustomers();
      PO_TestData.updateContacts(
        new List<Contact>{
          new Contact(Id = people[0].Id, HasOptedOutOfEmail = true),
          new Contact(Id = people[1].Id, HasOptedOutOfEmail = true)
        }
      );
      PO_OutreachWriter.batchLimit = 1;
      PO_PrepareUpdates.Result shown = PO_TestData.prepare('all', '');
      assertHas(shown.proposal, 'Drafts for 1 customer:\n- Cedar');
      assertHas(shown.proposal, 'Skipped, no draft, for 1 customer:\n- Ash');
      assertHas(shown.notes, 'left for a later batch): 1.');
    }
  }

  @IsTest
  static void shouldSaveNothing_WhenCustomerOptedOutAfterDraft() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      List<Contact> people = createThreeCustomers();
      PO_PrepareUpdates.Result shown = PO_TestData.prepare('all', '');
      PO_TestData.setOptOut(people[0], true);
      assertHas(
        PO_TestData.save(shown).errorMessage,
        'have changed since you saw the draft'
      );
      Assert.areEqual(0, getSaved().size(), 'Nothing saved');
    }
  }

  @IsTest
  static void shouldSaveNothing_WhenWordingChangedAfterDraft() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      createThreeCustomers();
      PO_PrepareUpdates.Result shown = PO_TestData.prepare('all', '');
      issue.Wording_Approved__c = false;
      update issue;
      issue.Customer_Wording__c = 'New wording';
      issue.Wording_Approved__c = true;
      update issue;
      assertHas(
        PO_TestData.save(shown).errorMessage,
        'have changed since you saw the draft'
      );
      Assert.areEqual(0, getSaved().size(), 'Nothing saved');
    }
  }

  @IsTest
  static void shouldSaveNothing_WhenIssueWasResolvedAfterDraft() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      createThreeCustomers();
      PO_PrepareUpdates.Result shown = PO_TestData.prepare('all', '');
      issue.Status__c = 'Resolved';
      update issue;
      assertHas(PO_TestData.save(shown).errorMessage, 'not active');
      Assert.areEqual(0, getSaved().size(), 'Nothing saved');
    }
  }

  @IsTest
  static void shouldSaveNothing_WhenTextWasNotShown() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      createThreeCustomers();
      PO_PrepareUpdates.Result shown = PO_TestData.prepare('all', '');
      shown.proposal += '\nAnd a 20% refund.';
      Assert.isFalse(PO_TestData.save(shown).isSuccess, 'Text was altered');
      Assert.areEqual(0, getSaved().size(), 'Nothing saved');
    }
  }

  @IsTest
  static void shouldSaveNothing_WhenIdsAreNotValid() {
    System.runAs(PO_TestData.getRunner()) {
      PO_PrepareUpdates.Result shown = new PO_PrepareUpdates.Result();
      shown.issueId = 'incomprehensible';
      shown.contactIds = 'internationalis;' + UserInfo.getUserId();
      Assert.areEqual(
        'Nothing was saved. Which issue is this about? Please give its title.',
        PO_TestData.save(shown).errorMessage,
        'Not an issue Id'
      );
    }
  }

  @IsTest
  static void shouldSaveEach_WhenCalledInBulk() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      PO_TestData.createMatchingCustomers(PO_TestData.BULK_SIZE);
      List<PO_PrepareUpdates.Request> requests = new List<PO_PrepareUpdates.Request>();
      for (Integer i = 1; i <= PO_TestData.BULK_SIZE; i++) {
        PO_PrepareUpdates.Request request = new PO_PrepareUpdates.Request();
        request.issueRef = PO_TestData.ISSUE_TITLE;
        request.customers = String.valueOf(i);
        requests.add(request);
      }
      Test.startTest();
      List<PO_SaveUpdates.Request> confirmed = new List<PO_SaveUpdates.Request>();
      for (
        PO_PrepareUpdates.Result shown : PO_PrepareUpdates.execute(requests)
      ) {
        confirmed.add(PO_TestData.toSaveRequest(shown));
      }
      List<PO_SaveUpdates.Result> results = PO_SaveUpdates.execute(confirmed);
      Test.stopTest();
      Assert.isTrue(results[250].isSuccess, results[250].errorMessage);
      Assert.areEqual(PO_TestData.BULK_SIZE, getSaved().size(), 'One each');
    }
  }
}
