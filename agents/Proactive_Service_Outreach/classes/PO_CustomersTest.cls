/** Tests who counts as affected by an issue, and what the list says is missing. */
@IsTest
private class PO_CustomersTest {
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

  private static String getList() {
    PO_FindCustomers.Result result = PO_TestData.findCustomers(
      PO_TestData.ISSUE_TITLE,
      '1'
    );
    Assert.isTrue(result.isSuccess, result.errorMessage);
    return result.customerList;
  }

  @IsTest
  static void shouldListCustomer_WhenCaseHasKeyword() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      Case record = PO_TestData.createKeywordCases(
        new List<Contact>{ PO_TestData.createContact('Ash') }
      )[0];
      String caseNumber = [
        SELECT CaseNumber
        FROM Case
        WHERE Id = :record.Id
      ]
      .CaseNumber;
      String shown = getList();
      assertHas(shown, 'Found: 1 customer. Page 1 of 1.');
      assertHas(
        shown,
        '1. Ash (Alder Example Ltd): open case ' + caseNumber + ', created '
      );
      assertHas(shown, 'has "sign-in" in its subject');
      assertHas(shown, PO_Text.INCOMPLETE);
    }
  }

  @IsTest
  static void shouldListCustomer_WhenAssetIsOfProduct() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      PO_TestData.createAsset(issue, PO_TestData.createContact('Birch'));
      assertHas(
        getList(),
        '1. Birch (Alder Example Ltd): has asset "Example licence" of the product'
      );
    }
  }

  @IsTest
  static void shouldGiveEveryReason_WhenSeveralRulesMatch() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      List<Contact> people = PO_TestData.createContacts(
        new List<String>{ 'Ash', 'Zelkova' }
      );
      PO_TestData.createAsset(issue, people[0]);
      Asset item = PO_TestData.createAsset(issue, people[1]);
      PO_TestData.createAsset(issue, people[1]);
      insert new Case(
        Subject = 'Other question',
        ContactId = people[1].Id,
        AssetId = item.Id
      );
      String shown = getList();
      assertHas(shown, 'Found: 2 customers');
      assertHas(shown, '1. Zelkova');
      assertHas(shown, 'is on an asset of the product; has asset');
      assertHas(shown, '" of the product and 1 more');
      assertHas(shown, '2. Ash');
    }
  }

  @IsTest
  static void shouldLeaveOut_WhenRecordsDoNotMatch() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      List<Contact> people = PO_TestData.createContacts(
        new List<String>{ 'Closed', 'Early', 'Unrelated', 'Obsolete' }
      );
      Case closedCase = PO_TestData.createKeywordCases(
        new List<Contact>{ people[0] }
      )[0];
      closedCase.Status = [
        SELECT MasterLabel
        FROM CaseStatus
        WHERE IsClosed = TRUE
        LIMIT 1
      ]
      .MasterLabel;
      update closedCase;
      Case earlyCase = PO_TestData.createKeywordCases(
        new List<Contact>{ people[1] }
      )[0];
      Test.setCreatedDate(earlyCase.Id, issue.Start__c.addHours(-1));
      insert new Case(Subject = 'Other question', ContactId = people[2].Id);
      Asset oldAsset = PO_TestData.createAsset(issue, people[3]);
      oldAsset.Status = 'Obsolete';
      update oldAsset;
      assertHas(getList(), 'Found: 0 customers');
    }
  }

  @IsTest
  static void shouldLeaveOutCase_WhenCreatedAfterTheEnd() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      PO_TestData.createMatchingCustomers(1);
      issue.End__c = Datetime.now().addHours(-2);
      update issue;
      assertHas(getList(), 'Found: 0 customers');
    }
  }

  @IsTest
  static void shouldCountRecords_WhenTheyHaveNoContact() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      Account customer = new Account(Name = 'Alder Example Ltd');
      insert customer;
      Asset item = new Asset(
        Name = 'Example licence',
        Product2Id = issue.Product__c,
        AccountId = customer.Id
      );
      insert item;
      insert new Case(Subject = 'No sign-in', AssetId = item.Id);
      String shown = getList();
      assertHas(shown, 'Found: 0 customers');
      assertHas(shown, 'Not listed: 1 matching case without a contact.');
      assertHas(shown, 'Not listed: 1 matching asset without a contact.');
    }
  }

  @IsTest
  static void shouldCountContact_WhenUserCanNotSeeIt() {
    Case record = new Case(ContactId = PO_TestData.createContact('Ash').Id);
    PO_Findings findings = new PO_Findings();
    findings.addMatch(
      record,
      PO_Findings.MatchRule.CASE_WITH_KEYWORD,
      'example reason'
    );
    findings.setContacts(new Map<Id, Contact>());
    Assert.areEqual('0 customers', findings.getTotal(), 'No name to show');
    assertHas(
      findings.getGaps(),
      'Not listed: 1 matching contact you have no access to.'
    );
  }

  @IsTest
  static void shouldSayCutOff_WhenThereAreTooManyRecords() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      PO_TestData.createMatchingCustomers(3);
      PO_Findings.scanLimit = 2;
      String shown = getList();
      assertHas(shown, 'Found: at least 2 customers');
      assertHas(shown, 'matched more than 2 records');
    }
  }

  @IsTest
  static void shouldContinueNumbers_WhenSecondPage() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      PO_TestData.createMatchingCustomers(21);
      String shown = PO_TestData.findCustomers(PO_TestData.ISSUE_TITLE, '2')
        .customerList;
      assertHas(shown, 'Found: 21 customers. Page 2 of 2.');
      assertHas(shown, '21. Bulk 1020');
      Assert.isFalse(shown.contains('Bulk 1019'), 'That is on page 1');
    }
  }

  private static String searchFor(String customerName) {
    PO_FindCustomers.Request request = new PO_FindCustomers.Request();
    request.issueRef = PO_TestData.ISSUE_TITLE;
    request.customerName = customerName;
    return PO_FindCustomers.execute(
        new List<PO_FindCustomers.Request>{ request }
      )[0]
      .customerList;
  }

  @IsTest
  static void shouldKeepNumber_WhenSearchingOneCustomer() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      PO_TestData.createMatchingCustomers(21);
      String shown = searchFor('bulk 1020');
      assertHas(shown, 'Of 21 customers found, these fit "bulk 1020":');
      assertHas(shown, '21. Bulk 1020');
      Assert.isFalse(shown.contains('Bulk 1019'), 'Only the one asked about');
    }
  }

  @IsTest
  static void shouldNotSayUnaffected_WhenCustomerIsNotFound() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      PO_TestData.createMatchingCustomers(1);
      assertHas(
        searchFor('Dogwood'),
        '"Dogwood" is not among the 1 customer found. This customer may still be affected.'
      );
    }
  }

  @IsTest
  static void shouldRefuseList_WhenIssueIsResolved() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      issue.Status__c = 'Resolved';
      update issue;
      Assert.areEqual(
        'This issue is not active, so affected customers are not listed.',
        PO_TestData.findCustomers(issue.Id, '1').errorMessage,
        'Resolved issue'
      );
    }
  }

  @IsTest
  static void shouldRefuseList_WhenIssueHasNoRule() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      issue.Product__c = null;
      issue.Keyword__c = 'ab';
      update issue;
      Assert.areEqual(
        PO_CustomerFinder.NO_RULES,
        PO_TestData.findCustomers(issue.Id, '1').errorMessage,
        'A keyword of 2 characters is too short'
      );
    }
  }

  @IsTest
  static void shouldAskForIssue_WhenNoneIsGiven() {
    System.runAs(PO_TestData.getRunner()) {
      Assert.areEqual(
        'Which issue is this about? Please give its title.',
        PO_TestData.findCustomers(' ', '1').errorMessage,
        'Blank reference'
      );
    }
  }

  @IsTest
  static void shouldKeepIssuesApart_WhenCalledInBulk() {
    System.runAs(PO_TestData.getRunner()) {
      PO_Service_Issue__c issue = PO_TestData.createIssue();
      PO_TestData.createMatchingCustomers(PO_TestData.BULK_SIZE);
      PO_Service_Issue__c other = issue.clone();
      other.Name = 'Another example fault';
      other.Keyword__c = 'delivery';
      insert other;
      List<PO_FindCustomers.Request> requests = new List<PO_FindCustomers.Request>();
      for (Integer i = 0; i < PO_TestData.BULK_SIZE; i++) {
        PO_FindCustomers.Request request = new PO_FindCustomers.Request();
        request.issueRef = Math.mod(i, 2) == 0 ? issue.Id : other.Id;
        requests.add(request);
      }
      Test.startTest();
      List<PO_FindCustomers.Result> results = PO_FindCustomers.execute(
        requests
      );
      Integer queries = Limits.getQueries();
      Test.stopTest();
      assertHas(results[250].customerList, 'Found: 251 customers');
      assertHas(results[249].customerList, 'Found: 0 customers');
      Assert.areEqual(5, queries, 'The same few queries for all requests');
    }
  }
}
