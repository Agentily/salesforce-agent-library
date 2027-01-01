/** Tests the approved answers, the contacts and the secret filter. */
@IsTest
private class IT_TroubleshootTest {
  private static final Integer BULK_SIZE = 251;

  private static IT_GetStep.Result getStep(String name, String stepNumber) {
    IT_GetStep.Request request = new IT_GetStep.Request();
    request.answerName = name;
    request.stepNumber = stepNumber;
    return IT_GetStep.execute(new List<IT_GetStep.Request>{ request })[0];
  }

  private static IT_HelpDeskInfo.Result getInfo() {
    return IT_HelpDeskInfo.execute(
      new List<IT_HelpDeskInfo.Request>{ new IT_HelpDeskInfo.Request() }
    )[0];
  }

  @IsTest
  static void shouldListOnlyAnswersWithSteps_WhenInfoIsRead() {
    IT_TestData.useConfig(null);
    Test.startTest();
    IT_HelpDeskInfo.Result result = getInfo();
    Test.stopTest();
    Assert.areEqual(
      'Power: No power (will not start)',
      result.topics,
      'An answer without steps should be left out'
    );
    Assert.areEqual('it@example.com', result.itContact, 'IT contact');
    Assert.areEqual(
      'security@example.com',
      result.securityContact,
      'Security contact'
    );
    Assert.isTrue(
      result.today.endsWith(IT_TicketRules.toIsoDate(Date.today())),
      'Today should be included: ' + result.today
    );
  }

  @IsTest
  static void shouldSayNothingIsSetUp_WhenConfigIsEmpty() {
    IT_Config.answers = new List<IT_Answer__mdt>();
    IT_Config.setting = new IT_Setting__mdt();
    Test.startTest();
    IT_HelpDeskInfo.Result result = getInfo();
    Test.stopTest();
    Assert.areEqual(
      'There are no approved answers.',
      result.topics,
      'No topics'
    );
    Assert.areEqual(IT_Config.NO_IT_CONTACT, result.itContact, 'No IT contact');
    Assert.areEqual(
      IT_Config.NO_SECURITY_CONTACT,
      result.securityContact,
      'No security contact'
    );
  }

  @IsTest
  static void shouldReadCustomMetadata_WhenEmployeeHasPermissionSet() {
    User employee = IT_TestData.createEmployee('reader', true);
    IT_HelpDeskInfo.Result result;
    System.runAs(employee) {
      Test.startTest();
      result = getInfo();
      Test.stopTest();
    }
    Assert.isTrue(result.isSuccess, 'The employee should be able to read it');
    Assert.isNotNull(result.itContact, 'A contact sentence is always given');
  }

  @IsTest
  static void shouldGiveOneStep_WhenAnswerIsFirstOpened() {
    IT_TestData.useConfig(null);
    Test.startTest();
    IT_GetStep.Result result = getStep(' power : No power', '');
    Test.stopTest();
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Assert.areEqual(IT_TestData.STEP_ONE, result.stepText, 'First step only');
    Assert.areEqual('2', result.nextStepNumber, 'Points to the second step');
  }

  @IsTest
  static void shouldGiveWholeStep_WhenTextIsLong() {
    IT_TestData.useConfig(null);
    Test.startTest();
    IT_GetStep.Result result = getStep('Power', '2');
    Test.stopTest();
    Assert.areEqual(
      IT_TestData.STEP_TWO,
      result.stepText,
      'Steps over 255 characters should not be cut'
    );
  }

  @IsTest
  static void shouldFindNoStep_WhenStepsRunOut() {
    IT_TestData.useConfig(null);
    Test.startTest();
    IT_GetStep.Result result = getStep('Power', '3');
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'There is no third step');
    Assert.areEqual(
      'There are no more approved steps for that problem.',
      result.errorMessage,
      'Reason'
    );
  }

  @IsTest
  static void shouldFindNoStep_WhenStepNumberIsNotANumber() {
    IT_TestData.useConfig(null);
    Test.startTest();
    IT_GetStep.Result result = getStep('Power', 'two');
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'Not a step number');
  }

  @IsTest
  static void shouldFindNoStep_WhenAnswerIsUnknown() {
    IT_TestData.useConfig(null);
    Test.startTest();
    IT_GetStep.Result result = getStep(null, '1');
    Test.stopTest();
    Assert.isFalse(result.isSuccess, 'There is no such answer');
    Assert.areEqual(
      'There is no approved answer for that problem.',
      result.errorMessage,
      'Reason'
    );
  }

  @IsTest
  static void shouldAnswerEveryRequest_WhenCalledInBulk() {
    IT_TestData.useConfig(null);
    List<IT_GetStep.Request> steps = new List<IT_GetStep.Request>();
    List<IT_HelpDeskInfo.Request> infos = new List<IT_HelpDeskInfo.Request>();
    for (Integer i = 0; i < BULK_SIZE; i++) {
      IT_GetStep.Request request = new IT_GetStep.Request();
      request.answerName = 'Power';
      steps.add(request);
      infos.add(new IT_HelpDeskInfo.Request());
    }
    Test.startTest();
    List<IT_GetStep.Result> stepResults = IT_GetStep.execute(steps);
    List<IT_HelpDeskInfo.Result> infoResults = IT_HelpDeskInfo.execute(infos);
    Test.stopTest();
    Assert.areEqual(BULK_SIZE, stepResults.size(), 'One step per request');
    Assert.areEqual(BULK_SIZE, infoResults.size(), 'One result per request');
    Assert.areEqual(
      IT_TestData.STEP_ONE,
      stepResults[BULK_SIZE - 1].stepText,
      'The last request gets its step too'
    );
  }

  @IsTest
  static void shouldRemoveSecret_WhenTextContainsOne() {
    Map<String, String> expectedByText = new Map<String, String>{
      'My password is sunshine and it fails' => 'My password is (removed) and it fails',
      'Password: Hunter2!' => 'Password: (removed)',
      'password "two words" fails' => 'password (removed) fails',
      'changed my password to Hunter22 today' => 'changed my password to (removed) today',
      'the code I got was 482 913' => 'the code I got was (removed)',
      'OTP 482913 not accepted' => 'OTP (removed) not accepted',
      '482913 is my login code' => '(removed) is my login code',
      'I typed Xk7!pQ2z and it failed' => 'I typed (removed) and it failed',
      'passphrase is correct-horse battery, it fails' => 'passphrase is (removed), it fails',
      'key 111111-222222-333333-444444-555555-666666-777777-888888' => 'key (removed)'
    };
    Test.startTest();
    for (String text : expectedByText.keySet()) {
      Assert.areEqual(
        expectedByText.get(text),
        IT_SecretFilter.clean(text),
        'Secret in: ' + text
      );
    }
    Test.stopTest();
  }

  @IsTest
  static void shouldKeepText_WhenNothingLooksLikeASecret() {
    List<String> texts = new List<String>{
      'My password is not working',
      'Password expired yesterday',
      'I reset my password 3 times',
      'The verification code never arrives',
      'Installer stops with error code 1603',
      'Printer 4021 on floor 2 is offline',
      'See https://help.example.com/A1?x=2b',
      'Mail to Sam.Lee1@example.com bounces'
    };
    Test.startTest();
    for (String text : texts) {
      Assert.areEqual(text, IT_SecretFilter.clean(text), 'Should be kept');
    }
    Test.stopTest();
  }

  @IsTest
  static void shouldReturnEmptyText_WhenNothingIsGiven() {
    Test.startTest();
    String cleaned = IT_SecretFilter.clean(null);
    Test.stopTest();
    Assert.areEqual('', cleaned, 'Blank text stays blank');
  }
}
