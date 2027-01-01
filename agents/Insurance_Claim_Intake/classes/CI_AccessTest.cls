/** Tests the packaged permission sets with users who have minimum access. */
@isTest
private with sharing class CI_AccessTest {
  private static final String AGENT_SET = 'CI_Insurance_Claim_Intake_Access';
  private static final String STAFF_SET = 'CI_Claims_Staff';

  private static Contact createPolicyholder() {
    Contact person = CI_TestData.createContacts(1)[0];
    insert CI_TestData.buildPolicy(person.Id, CI_TestData.POLICY_NUMBER);
    return person;
  }

  @isTest
  static void shouldOpenAndShowClaim_WhenUserHasOnlyTheAgentPermissionSet() {
    User agentUser = CI_TestData.createUser(AGENT_SET);
    Contact person = createPolicyholder();
    CI_TestData.useLossTypes();
    CI_OpenClaim.Result opened;
    CI_GetMyInsurance.Result shown;

    Test.startTest();
    System.runAs(agentUser) {
      opened = CI_TestData.open(CI_TestData.buildCheck(person.Id));
      shown = CI_TestData.getInsurance(person.Id);
    }
    Test.stopTest();

    Assert.areEqual('', opened.errorMessage, 'The claim should be opened');
    Assert.isTrue(
      shown.claims.contains(opened.claimNumber),
      'The claim should be shown: ' + shown.claims
    );
  }

  @isTest
  static void shouldReadPackagedTypes_WhenUserHasOnlyTheAgentPermissionSet() {
    User agentUser = CI_TestData.createUser(AGENT_SET);
    Integer expected = [
      SELECT COUNT()
      FROM CI_Loss_Type__mdt
      WHERE Is_Active__c = TRUE
    ];
    Integer found;

    Test.startTest();
    System.runAs(agentUser) {
      found = CI_LossTypes.getActive().size();
    }
    Test.stopTest();

    Assert.areEqual(expected, found, 'The agent must read every active type');
  }

  @isTest
  static void shouldNotReachObjects_WhenUserHasOnlyTheAgentPermissionSet() {
    User agentUser = CI_TestData.createUser(AGENT_SET);

    System.runAs(agentUser) {
      Assert.isFalse(
        Schema.SObjectType.CI_Claim__c.isAccessible(),
        'The agent user needs no direct access to claims'
      );
      Assert.isFalse(
        Schema.SObjectType.CI_Policy__c.isAccessible(),
        'The agent user needs no direct access to policies'
      );
    }
  }

  @isTest
  static void shouldNotSeeClaim_WhenStaffHaveNoSharing() {
    User staff = CI_TestData.createUser(STAFF_SET);
    Contact person = createPolicyholder();
    CI_TestData.useLossTypes();
    CI_TestData.open(CI_TestData.buildCheck(person.Id));
    Integer visible;

    Test.startTest();
    System.runAs(staff) {
      Assert.isTrue(
        Schema.SObjectType.CI_Claim__c.isUpdateable(),
        'Staff can edit claims that are shared with them'
      );
      visible = [SELECT COUNT() FROM CI_Claim__c WITH USER_MODE];
    }
    Test.stopTest();

    Assert.areEqual(0, visible, 'Claims are private until they are shared');
  }
}
