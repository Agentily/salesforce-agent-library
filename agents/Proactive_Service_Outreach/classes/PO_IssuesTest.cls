/** Tests listing and explaining service issues, and the rules on the issue record. */
@IsTest
private class PO_IssuesTest {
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

  @IsTest
  static void shouldListIssue_WhenActive() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      PO_ListIssues.Result result = PO_TestData.listIssues('1');
      Assert.isTrue(result.isSuccess, result.errorMessage);
      assertHas(result.issueList, 'you can see: 1. Page 1 of 1.');
      assertHas(
        result.issueList,
        PO_TestData.ISSUE_TITLE +
        ' | product: Example Portal | keyword: sign-in'
      );
      assertHas(result.issueList, 'customer wording: approved');
    }
  }

  @IsTest
  static void shouldListNothing_WhenNoIssueIsActive() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      issue.Status__c = 'Resolved';
      update issue;
      assertHas(PO_TestData.listIssues(null).issueList, 'you can see: 0.');
    }
  }

  @IsTest
  static void shouldShowLastPage_WhenPageIsTooHigh() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c template = PO_TestData.createIssue();
      List<PO_Service_Issue__c> issues = new List<PO_Service_Issue__c>();
      for (Integer i = 0; i < 10; i++) {
        PO_Service_Issue__c copy = template.clone();
        copy.Name = 'Newer issue ' + i;
        copy.Start__c = Datetime.now();
        issues.add(copy);
      }
      insert issues;
      String shown = PO_TestData.listIssues('99999').issueList;
      assertHas(shown, 'you can see: 11. Page 2 of 2.');
      assertHas(shown, '- ' + PO_TestData.ISSUE_TITLE);
      Assert.isFalse(shown.contains('Newer issue'), 'Those are on page 1');
    }
  }

  @IsTest
  static void shouldSeparateInternalSummary_WhenExplaining() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      PO_ExplainIssue.Result result = PO_TestData.explain('portal SIGN-IN');
      Assert.isTrue(result.isSuccess, result.errorMessage);
      assertHas(
        result.issueDetail,
        'Internal summary, not for customers: ' + PO_TestData.SECRET
      );
      assertHas(
        result.issueDetail,
        'Approved customer wording: ' + PO_TestData.WORDING
      );
    }
  }

  @IsTest
  static void shouldHideWording_WhenNotApproved() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      issue.Wording_Approved__c = false;
      update issue;
      String detail = PO_TestData.explain(issue.Id).issueDetail;
      assertHas(detail, 'Customer wording: not approved yet');
      Assert.isFalse(
        detail.contains(PO_TestData.WORDING),
        'Unapproved wording must not reach the agent'
      );
    }
  }

  @IsTest
  static void shouldFindNothing_WhenIssueIsDraft() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      issue.Status__c = 'Draft';
      update issue;
      Assert.isFalse(
        PO_TestData.explain(issue.Id).isSuccess,
        'Draft issues are hidden'
      );
    }
  }

  @IsTest
  static void shouldFindNothing_WhenTitleIsUnknown() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      Assert.areEqual(
        'No service issue with that title was found among those you can see.',
        PO_TestData.explain('100%_outage').errorMessage,
        'Wildcards are taken literally'
      );
    }
  }

  @IsTest
  static void shouldFindNothing_WhenIdIsOfAnotherObject() {
    System.runAs(PO_TestData.getRunner()) {
      Assert.isFalse(
        PO_TestData.explain(UserInfo.getUserId()).isSuccess,
        'A user is not an issue'
      );
    }
  }

  @IsTest
  static void shouldFindIssue_WhenTitleHasQuoteAndPercent() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      issue.Name = 'Can\'t pay: 50%_off code \\ fails';
      update issue;
      PO_ExplainIssue.Result result = PO_TestData.explain('50%_OFF code \\');
      Assert.isTrue(result.isSuccess, result.errorMessage);
    }
  }

  @IsTest
  static void shouldAskWhichIssue_WhenSeveralMatch() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      PO_Service_Issue__c other = issue.clone();
      other.Name = 'Example portal is slow';
      insert other;
      String message = PO_TestData.explain('example portal').errorMessage;
      assertHas(message, '2 issues match. Which one do you mean?');
      assertHas(message, other.Id);
    }
  }

  @IsTest
  static void shouldPreferExactTitle_WhenSeveralMatch() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      PO_Service_Issue__c other = issue.clone();
      other.Name = PO_TestData.ISSUE_TITLE + ' again';
      insert other;
      assertHas(
        PO_TestData.explain(PO_TestData.ISSUE_TITLE).issueDetail,
        'Title (internal): ' + PO_TestData.ISSUE_TITLE + '\n'
      );
    }
  }

  @IsTest
  static void shouldExplainEach_WhenCalledInBulk() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      List<PO_ExplainIssue.Request> requests = new List<PO_ExplainIssue.Request>();
      for (Integer i = 0; i < PO_TestData.BULK_SIZE; i++) {
        PO_ExplainIssue.Request request = new PO_ExplainIssue.Request();
        request.issueRef = Math.mod(i, 2) == 0
          ? PO_TestData.ISSUE_TITLE
          : 'Unknown issue';
        requests.add(request);
      }
      Test.startTest();
      List<PO_ExplainIssue.Result> results = PO_ExplainIssue.execute(requests);
      Integer queries = Limits.getQueries();
      Test.stopTest();
      Assert.areEqual(PO_TestData.BULK_SIZE, results.size(), 'One each');
      Assert.isTrue(results[250].isSuccess, 'Known issue');
      Assert.isFalse(results[249].isSuccess, 'Unknown issue');
      Assert.areEqual(1, queries, 'One query for all');
    }
  }

  @IsTest
  static void shouldRefuseChange_WhenWordingStaysApproved() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      issue.Customer_Wording__c = 'Everyone gets a refund.';
      Database.SaveResult result = Database.update(issue, false);
      Assert.isFalse(result.isSuccess(), 'Needs a new approval');
      assertHas(result.getErrors()[0].getMessage(), 'Untick Wording Approved');
    }
  }

  @IsTest
  static void shouldRefuseIssue_WhenEndIsBeforeStart() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      issue.End__c = issue.Start__c.addDays(-1);
      Assert.isFalse(
        Database.update(issue, false).isSuccess(),
        'The end can not be before the start'
      );
    }
  }
}
