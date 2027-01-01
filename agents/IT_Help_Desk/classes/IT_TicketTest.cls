/** Tests checking, logging and reading tickets, including refusals. */
@IsTest
private class IT_TicketTest {
  private static final Integer BULK_SIZE = 251;
  private static final String EMPLOYEE = 'worker';
  private static final String QUEUE_NAME = 'IT_Help_Desk_Test_Queue';

  @TestSetup
  static void createEmployee() {
    IT_TestData.createEmployee(EMPLOYEE, true);
  }

  private static User getEmployee() {
    return [SELECT Id FROM User WHERE LastName = :('Test ' + EMPLOYEE)];
  }

  private static IT_CheckTicket.Result check(IT_TicketRequest request) {
    return IT_CheckTicket.execute(new List<IT_TicketRequest>{ request })[0];
  }

  private static IT_LogTicket.Result log(IT_TicketRequest request) {
    return IT_LogTicket.execute(new List<IT_TicketRequest>{ request })[0];
  }

  private static IT_MyTickets.Result getTickets(String ticketNumber) {
    IT_MyTickets.Request request = new IT_MyTickets.Request();
    request.ticketNumber = ticketNumber;
    return IT_MyTickets.execute(new List<IT_MyTickets.Request>{ request })[0];
  }

  private static void assertRefused(IT_TicketRequest request, String reason) {
    IT_CheckTicket.Result result = check(request);
    Assert.isFalse(result.isSuccess, 'Should be refused: ' + reason);
    Assert.areEqual(reason, result.errorMessage, 'Reason');
    Assert.areEqual('', result.proposal, 'Nothing to confirm');
  }

  @IsTest
  static void shouldWordProposalAndSaveNothing_WhenProblemIsValid() {
    Test.startTest();
    IT_CheckTicket.Result result = check(
      IT_TestData.buildProblem(IT_TestData.SUMMARY)
    );
    Test.stopTest();
    Assert.areEqual(
      'IT problem: Laptop will not start\nAlready tried: Restarted twice\nEffect on work: Cannot work',
      result.proposal,
      'Proposal'
    );
    Assert.areEqual(0, [SELECT COUNT() FROM Case], 'Checking saves nothing');
  }

  @IsTest
  static void shouldSayNothingTried_WhenTriedIsBlank() {
    IT_TicketRequest request = IT_TestData.buildProblem(IT_TestData.SUMMARY);
    request.tried = 'None';
    Test.startTest();
    IT_CheckTicket.Result result = check(request);
    Test.stopTest();
    Assert.areEqual('Nothing yet', result.checkedTried, 'What was tried');
  }

  @IsTest
  static void shouldRemoveSecretAndWarn_WhenTextContainsPassword() {
    Test.startTest();
    IT_CheckTicket.Result result = check(
      IT_TestData.buildProblem('Cannot sign in, password is Hunter2!')
    );
    Test.stopTest();
    Assert.areEqual(
      'Cannot sign in, password is (removed)',
      result.checkedSummary,
      'The secret should be gone'
    );
    Assert.isTrue(
      result.proposal.contains(IT_TicketRules.SECRET_NOTE),
      'The employee should be warned'
    );
  }

  @IsTest
  static void shouldRefuse_WhenSummaryIsOnlyASecret() {
    Test.startTest();
    assertRefused(
      IT_TestData.buildProblem('Xk7!pQ2z'),
      IT_TicketRules.SECRET_NOTE + ' Say in a few words what happened.'
    );
    Test.stopTest();
  }

  @IsTest
  static void shouldRefuse_WhenImpactIsMissing() {
    IT_TicketRequest request = IT_TestData.buildProblem(IT_TestData.SUMMARY);
    request.impact = ' ';
    Test.startTest();
    assertRefused(request, 'Say how the problem affects your work.');
    Test.stopTest();
  }

  @IsTest
  static void shouldRefuse_WhenTypeIsUnknown() {
    IT_TicketRequest request = IT_TestData.buildProblem(IT_TestData.SUMMARY);
    request.ticketType = 'Complaint';
    Test.startTest();
    assertRefused(request, 'That type of ticket cannot be logged here.');
    Test.stopTest();
  }

  @IsTest
  static void shouldWordProposal_WhenAccessRequestIsValid() {
    Date neededBy = Date.today().addDays(IT_TicketRules.MAX_DAYS_AHEAD);
    Test.startTest();
    IT_CheckTicket.Result result = check(IT_TestData.buildAccess(neededBy));
    Test.stopTest();
    Assert.areEqual(
      'System: Example CRM\nReason: Joining the renewals project\nNeeded by: ' +
      IT_TicketRules.formatDate(neededBy),
      result.proposal,
      'Proposal'
    );
    Assert.areEqual(
      IT_TicketRules.toIsoDate(neededBy),
      result.checkedNeededBy,
      'The last allowed day is accepted'
    );
  }

  @IsTest
  static void shouldRefuse_WhenAccessReasonIsMissing() {
    IT_TicketRequest request = IT_TestData.buildAccess(Date.today());
    request.reason = null;
    Test.startTest();
    assertRefused(request, 'Say why you need access.');
    Test.stopTest();
  }

  @IsTest
  static void shouldRefuse_WhenAccessDateIsPast() {
    Test.startTest();
    assertRefused(
      IT_TestData.buildAccess(Date.today().addDays(-1)),
      'The date you need access by is in the past.'
    );
    Test.stopTest();
  }

  @IsTest
  static void shouldRefuse_WhenAccessDateIsTooFarAhead() {
    Test.startTest();
    assertRefused(
      IT_TestData.buildAccess(
        Date.today().addDays(IT_TicketRules.MAX_DAYS_AHEAD + 1)
      ),
      'The date can be up to 365 days ahead.'
    );
    Test.stopTest();
  }

  @IsTest
  static void shouldRefuse_WhenAccessDateDoesNotExist() {
    IT_TicketRequest request = IT_TestData.buildAccess(Date.today());
    request.neededBy = '2027-02-30';
    Test.startTest();
    assertRefused(request, 'Give a valid date you need access by.');
    Test.stopTest();
  }

  @IsTest
  static void shouldRefuse_WhenAccessDateIsWords() {
    IT_TicketRequest request = IT_TestData.buildAccess(Date.today());
    request.neededBy = 'soon';
    Test.startTest();
    assertRefused(request, 'Give a valid date you need access by.');
    Test.stopTest();
  }

  @IsTest
  static void shouldLogToQueueAndShowStatus_WhenQueueIsSetUp() {
    IT_TestData.useConfig(QUEUE_NAME);
    Group queue = IT_TestData.createQueue(QUEUE_NAME);
    User employee = getEmployee();
    IT_LogTicket.Result result;
    IT_MyTickets.Result status;
    System.runAs(employee) {
      Test.startTest();
      result = log(IT_TestData.buildAccess(Date.today()));
      status = getTickets(result.ticketNumber);
      Test.stopTest();
    }
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Assert.areEqual(
      'Logged as ticket ' +
        result.ticketNumber +
        '. Access is not approved yet: a person decides on the request.',
      result.message,
      'It should never say approved'
    );
    Case ticket = [
      SELECT OwnerId, Subject, Description, IT_Ticket_Type__c, ContactId
      FROM Case
    ];
    Assert.areEqual(queue.Id, ticket.OwnerId, 'Sent to the IT queue');
    Assert.areEqual(
      IT_TicketRules.ACCESS,
      ticket.IT_Ticket_Type__c,
      'Marked as an IT ticket'
    );
    Assert.isNull(ticket.ContactId, 'Not linked to a customer');
    Assert.isTrue(ticket.Description.contains('Not approved.'), 'Description');
    Assert.isTrue(status.isSuccess, 'Still visible after it moved to IT');
  }

  @IsTest
  static void shouldSetHighPriorityAndGiveContact_WhenIncidentIsLogged() {
    IT_TestData.useConfig(null);
    IT_LogTicket.Result result;
    System.runAs(getEmployee()) {
      Test.startTest();
      result = log(IT_TestData.buildIncident());
      Test.stopTest();
    }
    Assert.isTrue(result.isSuccess, result.errorMessage);
    Assert.isTrue(
      result.message.endsWith('contact security now: security@example.com'),
      result.message
    );
    Boolean hasHigh = false;
    for (
      Schema.PicklistEntry entry : Case.Priority.getDescribe()
        .getPicklistValues()
    ) {
      hasHigh = hasHigh || (entry.isActive() && entry.getValue() == 'High');
    }
    Assert.areEqual(
      hasHigh,
      [SELECT Priority FROM Case].Priority == 'High',
      'High if the org has that priority'
    );
  }

  @IsTest
  static void shouldLogWithoutQueue_WhenQueueNameIsWrong() {
    IT_TestData.useConfig('No_Such_Queue');
    IT_LogTicket.Result result;
    System.runAs(getEmployee()) {
      Test.startTest();
      result = log(IT_TestData.buildProblem(IT_TestData.SUMMARY));
      Test.stopTest();
    }
    Assert.isTrue(result.isSuccess, 'A wrong setting should not lose a ticket');
  }

  @IsTest
  static void shouldRefuseSecondTicket_WhenSameOneIsOpen() {
    IT_TestData.useConfig(null);
    IT_TicketRequest request = IT_TestData.buildProblem(IT_TestData.SUMMARY);
    IT_LogTicket.Result first;
    IT_LogTicket.Result second;
    System.runAs(getEmployee()) {
      Test.startTest();
      first = log(request);
      second = log(request);
      Test.stopTest();
    }
    Assert.isFalse(second.isSuccess, 'The second should be refused');
    Assert.isTrue(
      second.errorMessage.contains(first.ticketNumber),
      'It should name the first ticket: ' + second.errorMessage
    );
    Assert.areEqual(1, [SELECT COUNT() FROM Case], 'Only one ticket');
  }

  @IsTest
  static void shouldLogOnce_WhenSameTicketIsSentTwiceTogether() {
    IT_TestData.useConfig(null);
    IT_TicketRequest request = IT_TestData.buildProblem(IT_TestData.SUMMARY);
    List<IT_LogTicket.Result> results;
    System.runAs(getEmployee()) {
      Test.startTest();
      results = IT_LogTicket.execute(
        new List<IT_TicketRequest>{ request, request }
      );
      Test.stopTest();
    }
    Assert.isTrue(results[0].isSuccess, results[0].errorMessage);
    Assert.isFalse(results[1].isSuccess, 'The repeat should be refused');
    Assert.areEqual(1, [SELECT COUNT() FROM Case], 'Only one ticket');
  }

  @IsTest
  static void shouldLogNothing_WhenRequestIsInvalidAtSaveTime() {
    IT_TestData.useConfig(null);
    IT_LogTicket.Result result;
    System.runAs(getEmployee()) {
      Test.startTest();
      result = log(IT_TestData.buildProblem(null));
      Test.stopTest();
    }
    Assert.isFalse(result.isSuccess, 'Rules are checked again when saving');
    Assert.areEqual(0, [SELECT COUNT() FROM Case], 'Nothing saved');
  }

  @IsTest
  static void shouldLogNothing_WhenUserHasNoAccess() {
    IT_TestData.useConfig(null);
    User outsider = IT_TestData.createEmployee('outsider', false);
    IT_LogTicket.Result result;
    IT_MyTickets.Result status;
    System.runAs(outsider) {
      Test.startTest();
      result = log(IT_TestData.buildProblem(IT_TestData.SUMMARY));
      status = getTickets('all');
      Test.stopTest();
    }
    Assert.isFalse(result.isSuccess, 'No access to cases');
    Assert.areEqual(
      'The ticket was not logged. You may not have access to log tickets.',
      result.errorMessage,
      'No internal details'
    );
    Assert.isFalse(status.isSuccess, 'No tickets shown');
    Assert.areEqual(0, [SELECT COUNT() FROM Case], 'Nothing saved');
  }

  @IsTest
  static void shouldLogEveryTicket_WhenCalledInBulk() {
    IT_TestData.useConfig(null);
    List<IT_TicketRequest> requests = new List<IT_TicketRequest>();
    List<IT_MyTickets.Request> lookups = new List<IT_MyTickets.Request>();
    for (Integer i = 0; i < BULK_SIZE; i++) {
      requests.add(IT_TestData.buildProblem('Device ' + i + ' is broken'));
      lookups.add(new IT_MyTickets.Request());
    }
    List<IT_CheckTicket.Result> checks;
    List<IT_MyTickets.Result> statuses;
    System.runAs(getEmployee()) {
      Test.startTest();
      checks = IT_CheckTicket.execute(requests);
      IT_LogTicket.execute(requests);
      statuses = IT_MyTickets.execute(lookups);
      Test.stopTest();
    }
    Assert.areEqual(BULK_SIZE, checks.size(), 'One check per request');
    Assert.areEqual(
      BULK_SIZE,
      [SELECT COUNT() FROM Case WHERE IT_Ticket_Type__c != NULL],
      'Every ticket saved'
    );
    Assert.areEqual(BULK_SIZE, statuses.size(), 'One status per request');
    Assert.isTrue(
      statuses[0].tickets.endsWith('Only the newest 10 tickets are listed.'),
      'Says that the list is cut'
    );
  }

  @IsTest
  static void shouldHideTicket_WhenItBelongsToSomeoneElse() {
    IT_TestData.useConfig(null);
    String othersNumber;
    System.runAs(getEmployee()) {
      othersNumber = log(IT_TestData.buildProblem(IT_TestData.SUMMARY))
        .ticketNumber;
    }
    Assert.areNotEqual('', othersNumber, 'The other ticket should exist');
    User employee = IT_TestData.createEmployee('curious', true);
    IT_MyTickets.Result byNumber;
    IT_MyTickets.Result unknown;
    IT_MyTickets.Result all;
    System.runAs(employee) {
      Test.startTest();
      byNumber = getTickets(othersNumber);
      unknown = getTickets('99999999');
      all = getTickets('all');
      Test.stopTest();
    }
    Assert.isFalse(byNumber.isSuccess, 'Not their ticket');
    Assert.areEqual(
      unknown.errorMessage,
      byNumber.errorMessage,
      'Same answer as for a number that does not exist'
    );
    Assert.areEqual(
      'You have not logged any IT tickets.',
      all.errorMessage,
      'Nothing of their own'
    );
  }

  @IsTest
  static void shouldHideCase_WhenItIsNotAnItTicket() {
    // Created by the same user, so only the missing ticket type can hide it.
    Case customerCase = new Case(Subject = 'Customer question');
    System.runAs(getEmployee()) {
      insert customerCase;
    }
    String customerNumber = [
      SELECT CaseNumber
      FROM Case
      WHERE Id = :customerCase.Id
    ]
    .CaseNumber;
    IT_MyTickets.Result result;
    System.runAs(getEmployee()) {
      Test.startTest();
      result = getTickets(customerNumber);
      Test.stopTest();
    }
    Assert.isFalse(result.isSuccess, 'Customer cases are never shown');
  }

  @IsTest
  static void shouldShowOnlyPublishedComment_WhenTicketHasBoth() {
    IT_TestData.useConfig(null);
    String ticketNumber;
    System.runAs(getEmployee()) {
      ticketNumber = log(IT_TestData.buildProblem(IT_TestData.SUMMARY))
        .ticketNumber;
    }
    Id ticketId = [SELECT Id FROM Case WHERE CaseNumber = :ticketNumber].Id;
    insert new List<CaseComment>{
      new CaseComment(
        ParentId = ticketId,
        CommentBody = 'A part is on order',
        IsPublished = true
      ),
      new CaseComment(
        ParentId = ticketId,
        CommentBody = 'Internal note',
        IsPublished = false
      )
    };
    IT_MyTickets.Result result;
    System.runAs(getEmployee()) {
      Test.startTest();
      // Employees may leave out the leading zeros.
      result = getTickets(String.valueOf(Integer.valueOf(ticketNumber)));
      Test.stopTest();
    }
    Assert.isTrue(
      result.tickets.contains('A part is on order'),
      'Published comment'
    );
    Assert.isFalse(
      result.tickets.contains('Internal note'),
      'Internal comments stay internal'
    );
  }
}
