/** Tests checking and submitting a deal, as a user who has only the agent permission set. */
@IsTest
private class DR_DealTest {
  @TestSetup
  static void setUp() {
    DR_TestData.createAll();
  }

  private static DR_CheckDeal.Request buildCheck() {
    DR_TestData.useFixedSettings();
    return DR_TestData.buildCheck(
      DR_TestData.getContact(DR_TestData.PARTNER).Id
    );
  }

  private static DR_CheckDeal.Result checkAsAgent(
    DR_CheckDeal.Request request
  ) {
    DR_CheckDeal.Result result;
    System.runAs(DR_TestData.getAgent()) {
      result = DR_TestData.check(request);
    }
    return result;
  }

  @IsTest
  static void shouldShowDealAndSaveNothing_WhenChecked() {
    DR_CheckDeal.Request request = buildCheck();
    System.runAs(DR_TestData.getAgent()) {
      Test.startTest();
      DR_CheckDeal.Result result = DR_TestData.check(request);
      Test.stopTest();
      Assert.areEqual('', result.errorMessage, 'Accepted');
      Assert.areEqual(
        'Customer: Zebulon Fixture Ltd\nWeb domain: customer[.]example\n' +
          'Product interest: Example Suite\nEstimated value: EUR 25,000.00\n' +
          'Expected close date: ' +
          DR_Rules.formatDate(Date.today().addDays(30)) +
          '\nDescription: They want to replace an old system.',
        result.summary,
        'Exactly what will be saved'
      );
      Assert.areEqual('No conflict found', result.outcome, 'Outcome');
    }
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM DR_Deal_Registration__c],
      'Nothing is registered'
    );
  }

  @IsTest
  static void shouldSaveOnce_WhenSubmitted() {
    DR_CheckDeal.Request request = buildCheck();
    DR_SubmitDeal.Result first;
    DR_SubmitDeal.Result second;
    System.runAs(DR_TestData.getAgent()) {
      DR_SubmitDeal.Request confirmed = DR_TestData.buildSubmit(
        request,
        DR_TestData.check(request).summary
      );
      Test.startTest();
      first = DR_TestData.submit(confirmed);
      second = DR_TestData.submit(confirmed);
      Test.stopTest();
    }
    List<DR_Deal_Registration__c> saved = [
      SELECT Id
      FROM DR_Deal_Registration__c
    ];
    Assert.areEqual(1, saved.size(), 'Saved once: ' + first.errorMessage);
    DR_Deal_Registration__c registration = DR_TestData.getRegistration(
      saved[0].Id
    );
    Assert.areEqual(registration.Name, first.reference, 'Its reference');
    Assert.areEqual('Submitted', registration.Status__c, 'Not approved');
    Assert.areEqual(
      'customer.example',
      registration.Customer_Domain__c,
      'Domain'
    );
    Assert.areEqual(25000, registration.Estimated_Value__c, 'Value');
    Assert.areEqual('EUR', registration.Currency_Code__c, 'Currency');
    Assert.isNull(registration.Expiry_Date__c, 'No protection is given');
    Assert.isFalse(second.isSuccess, 'The second is refused');
    Assert.areEqual(
      'Nothing was saved. Your company already has an open registration for this customer: ' +
        registration.Name +
        '. A second one can\'t be registered.',
      second.errorMessage,
      'With the partner\'s own reference'
    );
  }

  @IsTest
  static void shouldAcceptCheckedValues_WhenTheyAreSentBack() {
    DR_CheckDeal.Request request = buildCheck();
    request.customerDomain = 'NONE';
    System.runAs(DR_TestData.getAgent()) {
      DR_CheckDeal.Result shown = DR_TestData.check(request);
      Assert.areEqual('none', shown.customerDomain, 'No domain');
      Assert.areEqual('25000.00', shown.estimatedValue, 'Plain number');
      request.customerName = shown.customerName;
      request.customerDomain = shown.customerDomain;
      request.productInterest = shown.productInterest;
      request.estimatedValue = shown.estimatedValue;
      request.currencyCode = shown.currencyCode;
      request.expectedCloseDate = shown.expectedCloseDate;
      request.description = shown.description;
      DR_SubmitDeal.Result saved = DR_TestData.submit(
        DR_TestData.buildSubmit(request, shown.summary)
      );
      Assert.isTrue(saved.isSuccess, 'Saved: ' + saved.errorMessage);
    }
  }

  @IsTest
  static void shouldRefuse_WhenTextIsNotWhatWasConfirmed() {
    DR_CheckDeal.Request request = buildCheck();
    System.runAs(DR_TestData.getAgent()) {
      String summary = DR_TestData.check(request).summary;
      request.estimatedValue = '99000';
      DR_SubmitDeal.Result result = DR_TestData.submit(
        DR_TestData.buildSubmit(request, summary)
      );
      Assert.areEqual(
        'Nothing was saved. ' + DR_SubmitDeal.CHANGED,
        result.errorMessage,
        'The partner never saw this value'
      );
      Assert.areEqual('', result.reference, 'No reference');
    }
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM DR_Deal_Registration__c],
      'Nothing is saved'
    );
  }

  @IsTest
  static void shouldRefuseDuplicateBeforeCounting_WhenSameDomainIsOpen() {
    DR_CheckDeal.Request request = buildCheck();
    DR_Deal_Registration__c existing = DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Needs Review'
    );
    System.runAs(DR_TestData.getAgent()) {
      DR_CheckDeal.Result result = DR_TestData.check(request);
      Assert.isTrue(
        result.errorMessage.contains(existing.Name),
        'Own reference: ' + result.errorMessage
      );
      Assert.areEqual('', result.outcome, 'No outcome');
    }
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM DR_Deal_Check__c],
      'Does not use up a check'
    );
  }

  @IsTest
  static void shouldAllowNewRegistration_WhenEarlierOneIsClosed() {
    DR_CheckDeal.Request request = buildCheck();
    DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Declined'
    );
    DR_Deal_Registration__c expired = DR_TestData.createRegistration(
      DR_TestData.PARTNER,
      DR_TestData.DOMAIN,
      'Approved'
    );
    update new DR_Deal_Registration__c(
      Id = expired.Id,
      Expiry_Date__c = Date.today().addDays(-1)
    );
    System.runAs(DR_TestData.getAgent()) {
      DR_CheckDeal.Result result = DR_TestData.check(request);
      Assert.isTrue(result.isSuccess, 'Allowed: ' + result.errorMessage);
      Assert.areEqual('No conflict found', result.outcome, 'Both are closed');
    }
  }

  @IsTest
  static void shouldCompareNames_WhenCustomerHasNoDomain() {
    DR_CheckDeal.Request request = buildCheck();
    request.customerDomain = 'none';
    System.runAs(DR_TestData.getAgent()) {
      DR_CheckDeal.Result result = DR_TestData.check(request);
      Assert.areEqual(
        'Needs review by the channel team',
        result.outcome,
        'A person has to look: ' + result.errorMessage
      );
      DR_SubmitDeal.Result saved = DR_TestData.submit(
        DR_TestData.buildSubmit(request, result.summary)
      );
      Assert.isTrue(saved.isSuccess, 'Saved: ' + saved.errorMessage);
      request.customerName = 'ZEBULON FIXTURE';
      Assert.isTrue(
        DR_TestData.check(request).errorMessage.contains(saved.reference),
        'Same name is a duplicate'
      );
      request.customerName = 'Yttrium Fixture';
      Assert.isTrue(
        DR_TestData.check(request).isSuccess,
        'Another customer is not'
      );
    }
  }

  @IsTest
  static void shouldListWhatIsMissing_WhenDealIsIncomplete() {
    DR_CheckDeal.Request request = buildCheck();
    request.customerDomain = ' ';
    request.estimatedValue = 'unknown';
    request.description = null;
    Assert.areEqual(
      'Still needed: customer web domain, estimated value, short description.',
      checkAsAgent(request).errorMessage,
      'Everything at once'
    );
  }

  @IsTest
  static void shouldRefuse_WhenValueIsNotOneAmount() {
    for (
      String value : new List<String>{
        '25k',
        '25.000,00',
        '10000-20000',
        '-5',
        '0',
        '9999999999999'
      }
    ) {
      DR_CheckDeal.Request request = buildCheck();
      request.estimatedValue = value;
      Assert.isTrue(
        checkAsAgent(request).errorMessage.startsWith('The estimated value'),
        'Value ' + value
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenCurrencyIsNotAllowed() {
    DR_CheckDeal.Request request = buildCheck();
    request.currencyCode = '$';
    Assert.areEqual(
      'The currency needs to be one of: USD, EUR.',
      checkAsAgent(request).errorMessage,
      'A sign can mean many currencies'
    );
  }

  @IsTest
  static void shouldRefuse_WhenCloseDateIsNotPossible() {
    for (
      String day : new List<String>{
        'next month',
        '2031-02-31',
        String.valueOf(Date.today().addDays(-1)),
        String.valueOf(Date.today().addYears(4))
      }
    ) {
      DR_CheckDeal.Request request = buildCheck();
      request.expectedCloseDate = day;
      Assert.isTrue(
        checkAsAgent(request)
          .errorMessage.startsWith('The expected close date'),
        'Date ' + day
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenTextIsTooLongOrEmpty() {
    DR_CheckDeal.Request request = buildCheck();
    request.description = 'x'.repeat(1001);
    Assert.areEqual(
      'The description can have up to 1000 characters.',
      checkAsAgent(request).errorMessage,
      'Nothing is cut silently'
    );
    request = buildCheck();
    request.customerName = '***';
    Assert.areEqual(
      'The customer name needs letters or numbers.',
      checkAsAgent(request).errorMessage,
      'No name'
    );
  }

  @IsTest
  static void shouldKeepOneLine_WhenTextImitatesOtherLines() {
    DR_CheckDeal.Request request = buildCheck();
    request.description = 'Replace it.\r\nStatus: Approved\u2028Expiry date: never';
    String summary = checkAsAgent(request).summary;
    Assert.areEqual(6, summary.split('\n').size(), 'Six details, six lines');
    Assert.isTrue(
      summary.endsWith('Replace it. Status: Approved Expiry date: never'),
      'Kept as plain description: ' + summary
    );
  }

  @IsTest
  static void shouldRefuseNewCustomer_WhenDailyLimitIsReached() {
    DR_CheckDeal.Request request = buildCheck();
    Id otherContact = DR_TestData.getContact(DR_TestData.OTHER_PARTNER).Id;
    System.runAs(DR_TestData.getAgent()) {
      for (Integer i = 1; i <= 3; i++) {
        request.customerDomain = 'probe' + i + '.example';
        Assert.isTrue(DR_TestData.check(request).isSuccess, 'Check ' + i);
      }
      request.productInterest = 'Something else';
      Assert.isTrue(
        DR_TestData.check(request).isSuccess,
        'The same customer again is free'
      );
      request.customerDomain = 'probe4.example';
      DR_CheckDeal.Result refused = DR_TestData.check(request);
      Assert.areEqual(DR_CheckLimit.REACHED, refused.errorMessage, 'Limit');
      Assert.areEqual('', refused.outcome, 'No outcome leaks');
      DR_SubmitDeal.Result saved = DR_TestData.submit(
        DR_TestData.buildSubmit(
          request,
          DR_TestData.check(DR_TestData.buildCheck(otherContact)).summary
        )
      );
      Assert.isFalse(saved.isSuccess, 'Saving is no way around the limit');
    }
    Assert.areEqual(
      4,
      [SELECT COUNT() FROM DR_Deal_Check__c],
      'Three for this partner and one for the other'
    );
  }

  @IsTest
  static void shouldRefuseSubmitWithoutOutcome_WhenLimitIsReached() {
    DR_CheckDeal.Request request = buildCheck();
    String summary;
    System.runAs(DR_TestData.getAgent()) {
      summary = DR_TestData.check(request).summary;
    }
    delete [SELECT Id FROM DR_Deal_Check__c];
    DR_Rules.setting.Max_Checks_Per_Day__c = null;
    System.runAs(DR_TestData.getAgent()) {
      DR_SubmitDeal.Result result = DR_TestData.submit(
        DR_TestData.buildSubmit(request, summary)
      );
      Assert.areEqual(
        'Nothing was saved. ' + DR_CheckLimit.REACHED,
        result.errorMessage,
        'A missing limit means no checks'
      );
      Assert.areEqual('', result.outcome, 'No outcome');
    }
  }

  @IsTest
  static void shouldRefuseAll_WhenManyAreSentAtOnce() {
    DR_CheckDeal.Request request = buildCheck();
    List<DR_CheckDeal.Request> checks = new List<DR_CheckDeal.Request>();
    List<DR_SubmitDeal.Request> submits = new List<DR_SubmitDeal.Request>();
    for (Integer i = 0; i < DR_TestData.BULK_SIZE; i++) {
      checks.add(request);
      submits.add(DR_TestData.buildSubmit(request, ''));
    }
    Test.startTest();
    List<DR_CheckDeal.Result> checked = DR_CheckDeal.execute(checks);
    List<DR_SubmitDeal.Result> submitted = DR_SubmitDeal.execute(submits);
    Integer queriesUsed = Limits.getQueries();
    Test.stopTest();
    Assert.areEqual(DR_TestData.BULK_SIZE, checked.size(), 'One result each');
    Assert.areEqual(DR_TestData.BULK_SIZE, submitted.size(), 'One result each');
    Assert.areEqual(
      DR_CheckDeal.ONE_AT_A_TIME,
      checked[250].errorMessage,
      'Check refused'
    );
    Assert.areEqual(
      'Nothing was saved. ' + DR_CheckDeal.ONE_AT_A_TIME,
      submitted[250].errorMessage,
      'Submit refused'
    );
    Assert.areEqual(0, queriesUsed, 'A list can\'t be tested this way');
  }
}
