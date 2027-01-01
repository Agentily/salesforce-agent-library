/** Proves what the agent user can do with only the packaged permission set. */
@IsTest
private class WP_AccessTest {
  private static final Date TODAY = Date.today();

  @TestSetup
  static void createRecords() {
    WP_TestData.createBase();
  }

  private static WP_CheckRegistration.Result check(Id customerId) {
    return WP_CheckRegistration.execute(
      new List<WP_CheckRegistration.Request>{
        WP_TestData.askRegistration(
          customerId,
          WP_TestData.PRODUCT_NAME,
          WP_TestData.SERIAL,
          String.valueOf(TODAY)
        )
      }
    )[0];
  }

  @IsTest
  static void shouldDoEverything_WhenUserHasOnlyThePermissionSet() {
    Contact owner = WP_TestData.getOwner();
    User agent = WP_TestData.createUser(WP_TestData.ACCESS);
    WP_TestData.useKettleTerm();
    System.runAs(agent) {
      WP_RegisterProduct.Result saved = WP_RegisterProduct.execute(
        new List<WP_RegisterProduct.Request>{
          WP_TestData.askSave(owner.Id, check(owner.Id))
        }
      )[0];
      Assert.isTrue(saved.isSuccess, 'Register: ' + saved.errorMessage);
      WP_GetMyProducts.Request listRequest = new WP_GetMyProducts.Request();
      listRequest.contactId = owner.Id;
      WP_GetMyProducts.Result shown = WP_GetMyProducts.execute(
        new List<WP_GetMyProducts.Request>{ listRequest }
      )[0];
      Assert.isTrue(shown.isSuccess, 'List: ' + shown.errorMessage);
      WP_OpenClaim.Result opened = WP_OpenClaim.execute(
        new List<WP_OpenClaim.Request>{
          WP_TestData.askOpen(
            owner.Id,
            WP_CheckClaim.execute(
              new List<WP_CheckClaim.Request>{
                WP_TestData.askClaim(owner.Id, '1', WP_TestData.PROBLEM)
              }
            )[0]
          )
        }
      )[0];
      Assert.isTrue(opened.isSuccess, 'Claim: ' + opened.errorMessage);
      Assert.areNotEqual('', opened.claimNumber, 'Claim number');
    }
  }

  @IsTest
  static void shouldHaveNoDirectAccess_WhenUserHasOnlyThePermissionSet() {
    Contact owner = WP_TestData.getOwner();
    WP_TestData.createKettle(owner.Id, WP_TestData.SERIAL, TODAY);
    User agent = WP_TestData.createUser(WP_TestData.ACCESS);
    System.runAs(agent) {
      for (
        SObjectType hidden : new List<SObjectType>{
          Asset.SObjectType,
          Case.SObjectType,
          Product2.SObjectType
        }
      ) {
        Assert.isFalse(
          hidden.getDescribe().isAccessible(),
          hidden + ' can\'t be read'
        );
        Assert.isFalse(
          hidden.getDescribe().isCreateable(),
          hidden + ' can\'t be created'
        );
      }
      try {
        List<Asset> found = [SELECT Id FROM Asset WITH USER_MODE];
        Assert.fail('The query must be refused, but found ' + found.size());
      } catch (QueryException e) {
        Assert.isTrue(e.getMessage().contains('Asset'), 'Refused for Asset');
      }
    }
  }

  @IsTest
  static void shouldHaveClassAccess_WhenPermissionSetIsAssigned() {
    Set<String> granted = new Set<String>();
    Set<Id> classIds = new Set<Id>();
    for (SetupEntityAccess access : [
      SELECT SetupEntityId
      FROM SetupEntityAccess
      WHERE Parent.Name = :WP_TestData.ACCESS AND SetupEntityType = 'ApexClass'
    ]) {
      classIds.add(access.SetupEntityId);
    }
    for (ApexClass found : [SELECT Name FROM ApexClass WHERE Id IN :classIds]) {
      granted.add(found.Name);
    }
    Assert.areEqual(
      new Set<String>{
        'OtpGenerator',
        'WP_CheckClaim',
        'WP_CheckRegistration',
        'WP_GetMyProducts',
        'WP_GetToday',
        'WP_OpenClaim',
        'WP_RegisterProduct'
      },
      granted,
      'Exactly the actions the agent calls'
    );
  }

  @IsTest
  static void shouldVerifyCustomer_WhenTheEmailedCodeIsRight() {
    User agent = WP_TestData.createUser(WP_TestData.ACCESS);
    // No account, so the contact triggers of an org have nothing to roll up.
    insert new Contact(
      LastName = 'Example-Verified',
      Email = 'verified@example.com',
      OwnerId = agent.Id,
      Verification_Code__c = '123456',
      Verification_Expiry__c = Datetime.now().addMinutes(5)
    );
    System.runAs(agent) {
      Assert.areEqual(false, verify('654321'), 'A wrong code is refused');
      Assert.areEqual(true, verify('123456'), 'The right code is accepted');
    }
  }

  private static Boolean verify(String code) {
    Flow.Interview run = Flow.Interview.createInterview(
      'Verify_OTP',
      new Map<String, Object>{
        'Email' => 'verified@example.com',
        'OtpCode' => code
      }
    );
    run.start();
    return (Boolean) run.getVariableValue('IsValid');
  }
}
