/** Tests replies to questions from candidates. */
@IsTest
private class RC_ReplyTest {
  private static final String LONG_ANSWER =
    'You can apply online. '.repeat(20) + 'The end.';

  @TestSetup
  static void setUp() {
    RC_TestData.createAll();
  }

  private static RC_WriteReply.Result write(
    String keys,
    String opening,
    String facts
  ) {
    RC_TestData.useFixedSettings();
    RC_ReplyWriter.approvedAnswers = new List<RC_Answer__mdt>{
      new RC_Answer__mdt(
        DeveloperName = 'Apply',
        Question__c = 'How do I apply?',
        Answer__c = LONG_ANSWER,
        Is_Sample__c = false
      ),
      new RC_Answer__mdt(
        DeveloperName = 'Steps',
        Question__c = 'What are the steps?',
        Answer__c = 'Example steps.',
        Is_Sample__c = true
      ),
      new RC_Answer__mdt(DeveloperName = 'Unfinished', Question__c = 'Pay?')
    };
    RC_WriteReply.Request request = new RC_WriteReply.Request();
    request.answerKeys = keys;
    request.opening = opening;
    request.facts = facts;
    RC_WriteReply.Result result;
    System.runAs(RC_TestData.getRecruiter()) {
      result = RC_WriteReply.execute(
        new List<RC_WriteReply.Request>{ request }
      )[0];
    }
    return result;
  }

  @IsTest
  static void shouldUseApprovedTextWordForWord_WhenKeyIsGiven() {
    Assert.areEqual(
      'Hello,\n\nThank you for your question.\n\n' +
        LONG_ANSWER +
        '\n\nKind regards,\nExample Hiring Team',
      write('[apply]', '', '').reply,
      'Nothing is added or cut'
    );
  }

  @IsTest
  static void shouldMarkSample_WhenAnswerIsSample() {
    Assert.isTrue(
      write('Steps', '', '')
        .reply.contains('[SAMPLE WORDING, replace before use] Example steps.'),
      'A sample can\'t pass as a real answer'
    );
  }

  @IsTest
  static void shouldGiveRecordedFacts_WhenAsked() {
    RC_WriteReply.Result result = write(
      '',
      RC_TestData.OPENING,
      'location, work arrangement, closing date, status'
    );
    Assert.isTrue(
      result.reply.contains(
        'Example Engineer:\n- Location: Example City\n- Work arrangement: Hybrid\n- Closing date: Wed 5 Feb 2031\n- Status: Open'
      ),
      'Reply: ' + result.reply + result.errorMessage
    );
  }

  @IsTest
  static void shouldSayNotRecorded_WhenFactIsBlank() {
    Assert.areEqual(
      'The employment type of Example Engineer is not recorded.',
      write('', RC_TestData.OPENING, 'employment type').errorMessage,
      'Nothing is made up'
    );
  }

  @IsTest
  static void shouldRefuse_WhenFactIsNotAllowed() {
    Assert.isTrue(
      write('', RC_TestData.OPENING, 'salary')
        .errorMessage.startsWith('The facts you can give are:'),
      'Only candidate-facing facts'
    );
  }

  @IsTest
  static void shouldRefuse_WhenKeyIsUnknown() {
    Assert.areEqual(
      'There is no approved answer to that question.',
      write('Visa', '', '').errorMessage,
      'Says so'
    );
  }

  @IsTest
  static void shouldRefuse_WhenAnswerIsUnfinished() {
    Assert.isFalse(write('Unfinished', '', '').isSuccess, 'No empty answer');
  }

  @IsTest
  static void shouldRefuse_WhenNothingIsChosen() {
    Assert.isFalse(write('', '', '').isSuccess, 'No empty reply');
  }

  @IsTest
  static void shouldAskForOpening_WhenFactsAreAskedWithoutOne() {
    Assert.areEqual(
      'Which job opening? Give a name or a number.',
      write('', '', 'location').errorMessage,
      'Asks which one'
    );
  }

  @IsTest
  static void shouldListAnswersWithKeys_WhenRead() {
    write('', '', '');
    RC_GetAnswers.Request request = new RC_GetAnswers.Request();
    request.maxAnswers = '60';
    Test.startTest();
    String answers = RC_GetAnswers.execute(
        new List<RC_GetAnswers.Request>{ request }
      )[0]
      .answers;
    Test.stopTest();
    Assert.isTrue(
      answers.contains('- [Apply] How do I apply?\n  ' + LONG_ANSWER) &&
        answers.contains(
          '- [Steps] What are the steps?\n  (SAMPLE) Example steps.'
        ) &&
        !answers.contains('Unfinished'),
      'Answers: ' + answers
    );
  }

  @IsTest
  static void shouldSayThereAreNone_WhenNothingIsApproved() {
    RC_ReplyWriter.approvedAnswers = new List<RC_Answer__mdt>();
    Assert.areEqual(
      'There are no approved answers yet.',
      RC_GetAnswers.execute(
          new List<RC_GetAnswers.Request>{ new RC_GetAnswers.Request() }
        )[0]
        .answers,
      'Nothing is made up'
    );
  }
}
