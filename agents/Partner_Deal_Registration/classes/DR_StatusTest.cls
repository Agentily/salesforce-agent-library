/** Tests what partners are told about registrations, and how approvals are dated. */
@IsTest
private class DR_StatusTest {
  @TestSetup
  static void setUp() {
    DR_TestData.createAll();
  }

  private static DR_MyRegistrations.Result showAsAgent(
    String partnerName,
    String search
  ) {
    Id contactId = DR_TestData.getContact(partnerName).Id;
    DR_MyRegistrations.Result result;
    System.runAs(DR_TestData.getAgent()) {
      result = DR_TestData.showMine(contactId, search);
    }
    return result;
  }

  @IsTest
  static void shouldShowDecision_WhenApproved() {
    DR_TestData.useFixedSettings();
    DR_Deal_Registration__c registration = DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Submitted'
    );
    update new DR_Deal_Registration__c(
      Id = registration.Id,
      Status__c = 'Approved',
      Partner_Decision_Reason__c = 'Complete and new.'
    );
    Assert.areEqual(
      'Showing 1 of 1, newest first:\n\nReference: ' +
        registration.Name +
        '\nCustomer: Customer of customer.example (customer[.]example)\nSubmitted: ' +
        DR_Rules.formatDate(Date.today()) +
        '\nStatus: Approved\nDecision reason: Complete and new.\nExpiry date: ' +
        DR_Rules.formatDate(Date.today().addDays(60)),
      showAsAgent(DR_TestData.PARTNER, registration.Name).registrations,
      'Dated from the setting'
    );
  }

  @IsTest
  static void shouldHideDraftReason_WhenNotDecided() {
    DR_Deal_Registration__c registration = DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Needs Review'
    );
    update new DR_Deal_Registration__c(
      Id = registration.Id,
      Partner_Decision_Reason__c = 'Draft text',
      Channel_Review_Note__c = 'Internal text'
    );
    String shown = showAsAgent(DR_TestData.PARTNER, 'all').registrations;
    Assert.isTrue(
      shown.endsWith(
        'Status: Needs review by the channel team, no decision yet'
      ),
      'Only the status: ' + shown
    );
  }

  @IsTest
  static void shouldSayExpired_WhenApprovalHasEnded() {
    DR_Deal_Registration__c registration = DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Approved'
    );
    update new DR_Deal_Registration__c(
      Id = registration.Id,
      Expiry_Date__c = Date.today().addDays(-1)
    );
    Assert.isTrue(
      showAsAgent(DR_TestData.PARTNER, 'all')
        .registrations.contains('Status: Expired (it was approved)'),
      'Expired yesterday'
    );
  }

  @IsTest
  static void shouldFindOwnDeal_WhenSearchingDifferentWays() {
    DR_Deal_Registration__c registration = DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Submitted'
    );
    for (
      String search : new List<String>{
        registration.Name.toLowerCase(),
        registration.Name.removeStart('DR-'),
        'https://www.customer.example/x',
        'customer OF',
        'all',
        ''
      }
    ) {
      Assert.isTrue(
        showAsAgent(DR_TestData.PARTNER, search).isSuccess,
        'Search: ' + search
      );
    }
  }

  @IsTest
  static void shouldAnswerTheSame_WhenItBelongsToOtherPartnerOrNobody() {
    DR_Deal_Registration__c foreign = DR_TestData.createRegistration(
      DR_TestData.OTHER_PARTNER,
      DR_TestData.DOMAIN,
      'Approved'
    );
    Assert.areEqual(
      DR_MyRegistrations.NONE_YET,
      showAsAgent(DR_TestData.PARTNER, foreign.Name).errorMessage,
      'No own registrations'
    );
    DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      'mine.example',
      'Submitted'
    );
    for (
      String search : new List<String>{
        foreign.Name,
        DR_TestData.DOMAIN,
        'DR-99999999'
      }
    ) {
      DR_MyRegistrations.Result result = showAsAgent(
        DR_TestData.PARTNER,
        search
      );
      Assert.areEqual(
        DR_MyRegistrations.NOT_FOUND,
        result.errorMessage,
        'Same words for ' + search
      );
      Assert.areEqual('', result.registrations, 'Nothing is shown');
    }
  }

  @IsTest
  static void shouldAnswerEachPartner_WhenManyAskAtOnce() {
    Id ownContact = DR_TestData.getContact(DR_TestData.PARTNER).Id;
    Id otherContact = DR_TestData.getContact(DR_TestData.OTHER_PARTNER).Id;
    DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Submitted'
    );
    List<DR_MyRegistrations.Request> requests = new List<DR_MyRegistrations.Request>();
    List<DR_GetPartner.Request> partnerRequests = new List<DR_GetPartner.Request>();
    for (Integer i = 0; i < DR_TestData.BULK_SIZE; i++) {
      Id contactId = Math.mod(i, 2) == 0 ? ownContact : otherContact;
      DR_MyRegistrations.Request request = new DR_MyRegistrations.Request();
      request.contactId = contactId;
      requests.add(request);
      DR_GetPartner.Request partnerRequest = new DR_GetPartner.Request();
      partnerRequest.contactId = contactId;
      partnerRequests.add(partnerRequest);
    }
    System.runAs(DR_TestData.getAgent()) {
      Test.startTest();
      List<DR_MyRegistrations.Result> shown = DR_MyRegistrations.execute(
        requests
      );
      List<DR_GetPartner.Result> partners = DR_GetPartner.execute(
        partnerRequests
      );
      Integer queriesUsed = Limits.getQueries();
      Test.stopTest();
      Assert.areEqual(3, queriesUsed, 'No query for each request');
      Assert.isTrue(shown[250].isSuccess, 'The partner with a deal');
      Assert.areEqual(
        DR_MyRegistrations.NONE_YET,
        shown[249].errorMessage,
        'The partner without'
      );
      Assert.areEqual(DR_TestData.PARTNER, partners[250].partnerName, 'First');
      Assert.areEqual(
        DR_TestData.OTHER_PARTNER,
        partners[249].partnerName,
        'Second'
      );
    }
  }

  @IsTest
  static void shouldKeepDate_WhenPersonSetIt() {
    DR_TestData.useFixedSettings();
    DR_Deal_Registration__c registration = DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Submitted'
    );
    Date chosen = Date.today().addDays(7);
    registration.Status__c = 'Approved';
    registration.Expiry_Date__c = chosen;
    update registration;
    Assert.areEqual(
      chosen,
      DR_TestData.getRegistration(registration.Id).Expiry_Date__c,
      'The person decides'
    );
    registration.Expiry_Date__c = null;
    update registration;
    Assert.isNull(
      DR_TestData.getRegistration(registration.Id).Expiry_Date__c,
      'Only the approval itself sets a date'
    );
  }
}
