/**
 * @description Test class for Customer Service Agent Flows
 * Tests all flows used in the customer service agent recipe
 */
@IsTest
private class CustomerServiceAgentFlowTest {
  @TestSetup
  static void setup() {
    // Create test contact with customer ID
    Contact testContact = new Contact(
      FirstName = 'Test',
      LastName = 'Customer',
      Email = 'test@example.com',
      Customer_ID__c = 'CUST-12345',
      Loyalty_Tier__c = 'Premium'
    );
    insert testContact;

    // Create test account
    Account testAccount = new Account(Name = 'Test Account');
    insert testAccount;

    testContact.AccountId = testAccount.Id;
    update testContact;
  }

  @IsTest
  static void testFetchCustomerSuccess() {
    // Set input variables for the flow
    Map<String, Object> inputs = new Map<String, Object>();
    inputs.put('customer_id', 'CUST-12345');

    // Run the flow
    Test.startTest();
    Flow.Interview.FetchCustomer flowInterview = new Flow.Interview.FetchCustomer(
      inputs
    );
    flowInterview.start();
    Test.stopTest();

    // Verify the expected outcome
    String tier = (String) flowInterview.getVariableValue('tier');

    Assert.areEqual(true, flowInterview.getVariableValue('found'));
    Assert.areEqual('Premium', tier, 'Tier should match');
  }

  @IsTest
  static void testCreateCaseSuccess() {
    Map<String, Object> inputs = new Map<String, Object>();
    inputs.put('subject', 'Test Case Subject');

    Test.startTest();
    Flow.Interview.CreateCase flowInterview = new Flow.Interview.CreateCase(
      inputs
    );
    flowInterview.start();
    Test.stopTest();

    String caseNumber = (String) flowInterview.getVariableValue('case_number');
    Case created = [SELECT CaseNumber, Subject FROM Case LIMIT 1];
    Assert.areEqual(
      created.CaseNumber,
      caseNumber,
      'Real case number expected'
    );
    Assert.areEqual('Test Case Subject', created.Subject);
  }

  @IsTest
  static void testSearchKnowledgeBase() {
    // Set input variables for the flow
    Map<String, Object> inputs = new Map<String, Object>();
    inputs.put('issue_type', 'Technical');
    inputs.put('keywords', 'password reset');

    // Run the flow
    Test.startTest();
    Flow.Interview.SearchKnowledgeBase flowInterview = new Flow.Interview.SearchKnowledgeBase(
      inputs
    );
    flowInterview.start();
    Test.stopTest();

    // Verify the flow executes and returns articles
    List<String> articles = (List<String>) flowInterview.getVariableValue(
      'articles'
    );
    Assert.areNotEqual(null, articles, 'Articles should be returned');
    Assert.areEqual(
      true,
      articles.size() > 0,
      'At least one article should be returned'
    );
  }

  @IsTest
  static void testEscalateCase() {
    Case c = new Case(Subject = 'Needs help');
    insert c;
    Map<String, Object> inputs = new Map<String, Object>();
    inputs.put('case_id', c.Id);
    inputs.put('reason', 'Complex technical issue');

    Test.startTest();
    Flow.Interview.EscalateCase flowInterview = new Flow.Interview.EscalateCase(
      inputs
    );
    flowInterview.start();
    Test.stopTest();

    Boolean escalated = (Boolean) flowInterview.getVariableValue('escalated');
    Assert.areEqual(true, escalated, 'Case should be escalated');
    c = [SELECT IsEscalated, Escalation_Reason__c FROM Case WHERE Id = :c.Id];
    Assert.isTrue(c.IsEscalated, 'Case record should be updated');
    Assert.areEqual('Complex technical issue', c.Escalation_Reason__c);
  }

  @IsTest
  static void unknownRecordsAreNotReportedAsFound() {
    Flow.Interview.FetchCustomer fetch = new Flow.Interview.FetchCustomer(
      new Map<String, Object>{ 'customer_id' => 'NOPE' }
    );
    fetch.start();
    Assert.areNotEqual(true, fetch.getVariableValue('found'));
    Flow.Interview.EscalateCase esc = new Flow.Interview.EscalateCase(
      new Map<String, Object>{ 'case_id' => '', 'reason' => 'x' }
    );
    esc.start();
    Assert.areNotEqual(true, esc.getVariableValue('escalated'));
  }
}
