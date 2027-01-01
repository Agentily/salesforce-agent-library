/** Tests the list of due complaints and the view of one complaint. */
@IsTest
private class CH_ViewTest {
  @TestSetup
  static void createRunner() {
    CH_TestData.createRunner();
  }

  private static CH_ListDueComplaints.Result listDue(
    String daysAhead,
    String page
  ) {
    CH_ListDueComplaints.Request request = new CH_ListDueComplaints.Request();
    request.daysAhead = daysAhead;
    request.page = page;
    CH_ListDueComplaints.Result result;
    System.runAs(CH_TestData.getRunner()) {
      result = CH_ListDueComplaints.execute(
        new List<CH_ListDueComplaints.Request>{ request }
      )[0];
    }
    return result;
  }

  private static List<CH_GetComplaint.Result> getAll(List<String> references) {
    List<CH_GetComplaint.Request> requests = new List<CH_GetComplaint.Request>();
    for (String reference : references) {
      CH_GetComplaint.Request request = new CH_GetComplaint.Request();
      request.complaintRef = reference;
      requests.add(request);
    }
    List<CH_GetComplaint.Result> results;
    System.runAs(CH_TestData.getRunner()) {
      results = CH_GetComplaint.execute(requests);
    }
    return results;
  }

  private static CH_GetComplaint.Result get(String reference) {
    return getAll(new List<String>{ reference })[0];
  }

  @IsTest
  static void shouldPutMostUrgentFirst_WhenSeveralAreDue() {
    CH_TestData.useSettings(3, 20, true, true);
    Contact person = CH_TestData.createCustomer();
    CH_Complaint__c soon = CH_TestData.createComplaint(person, 2, 10);
    CH_Complaint__c late = CH_TestData.createComplaint(person, -4, 10);
    CH_Complaint__c later = CH_TestData.createComplaint(person, 4, 10);
    String shown = listDue('', '').complaintList;
    Assert.isTrue(
      shown.startsWith('Open complaints you can see that are overdue: 1.'),
      'Counts: ' + shown
    );
    Assert.isTrue(shown.contains('1. ' + late.Name), 'Overdue first: ' + shown);
    Assert.isTrue(shown.contains('2. ' + soon.Name), 'Then soon: ' + shown);
    Assert.isFalse(shown.contains(later.Name), 'Due in four days: ' + shown);
    Assert.isTrue(
      listDue('4', '1').complaintList.contains(later.Name),
      'A longer period'
    );
  }

  @IsTest
  static void shouldLeaveOut_WhenResponseIsSentOrClosed() {
    Contact person = CH_TestData.createCustomer();
    CH_Complaint__c sent = CH_TestData.createComplaint(person, -4, -2);
    sent.Final_Response_Sent_Date__c = Date.today();
    CH_Complaint__c acknowledged = CH_TestData.createComplaint(person, -4, 9);
    acknowledged.Acknowledgement_Sent_Date__c = Date.today();
    update new List<CH_Complaint__c>{ sent, acknowledged };
    String shown = listDue('3', '1').complaintList;
    Assert.isFalse(shown.contains(sent.Name), 'Final response sent');
    Assert.isFalse(shown.contains(acknowledged.Name), 'Nothing due soon');
  }

  @IsTest
  static void shouldNameFlagged_WhenNotDueYet() {
    Contact person = CH_TestData.createCustomer();
    CH_Complaint__c flagged = CH_TestData.createComplaint(person, 30, 50);
    flagged.Needs_Person_Review__c = true;
    update flagged;
    Assert.isTrue(
      listDue('0', '1')
        .complaintList.contains(
          'whatever their due date: ' + flagged.Name + '.'
        ),
      'The flag is always shown'
    );
  }

  @IsTest
  static void shouldShowNextPage_WhenThereAreMoreThanTen() {
    CH_TestData.createComplaints(CH_TestData.createManyPeople());
    String first = listDue('3', '1').complaintList;
    String last = listDue('3', '99').complaintList;
    Assert.isTrue(first.contains('Page 1 of 26.'), 'First page: ' + first);
    Assert.isTrue(first.contains('\n10. CMP-'), 'Ten on a page');
    Assert.isFalse(first.contains('\n11. CMP-'), 'Not eleven');
    Assert.isTrue(last.contains('\n251. CMP-'), 'Last page: ' + last);
  }

  @IsTest
  static void shouldRefusePeriod_WhenItIsNotPossible() {
    Assert.areEqual(
      'I can look from 0 to 60 days ahead.',
      listDue('61', '1').errorMessage,
      'Too long'
    );
    Assert.areEqual(
      'I can look from 0 to 60 days ahead.',
      listDue('soon', '1').errorMessage,
      'Not a number'
    );
  }

  @IsTest
  static void shouldReportSettings_WhenNotValid() {
    CH_TestData.useSettings(9, 1, true, true);
    CH_ListDueComplaints.Result result = listDue('', '');
    Assert.isFalse(result.isSuccess, 'No list');
    Assert.isTrue(
      result.errorMessage.contains('deadline settings'),
      'Reason: ' + result.errorMessage
    );
  }

  @IsTest
  static void shouldShowFactsAndEntries_WhenComplaintIsFound() {
    Contact person = CH_TestData.createCustomer();
    CH_Complaint__c record = CH_TestData.createComplaint(person, -1, 9);
    insert new List<CH_Complaint_Entry__c>{
      new CH_Complaint_Entry__c(
        Complaint__c = record.Id,
        Type__c = 'Note',
        Details__c = 'Called the carrier.'
      ),
      new CH_Complaint_Entry__c(
        Complaint__c = record.Id,
        Type__c = 'Draft Response',
        Details__c = 'Secret draft text'
      )
    };
    String shown = get(record.Name.toLowerCase()).complaintDetail;
    for (
      String expected : new List<String>{
        'Complaint: ' + record.Name,
        'Status: New',
        'Customer: ' + CH_TestData.PERSON_NAME,
        'What the customer says happened: ' + CH_TestData.HAPPENED,
        'Acknowledgement: OVERDUE by 1 day',
        'Decision, recorded by a person: not recorded',
        'Note: Called the carrier.',
        'Draft Response: saved, not sent by the agent.'
      }
    ) {
      Assert.isTrue(shown.contains(expected), expected + ' in: ' + shown);
    }
    Assert.isFalse(shown.contains('Secret draft'), 'Drafts stay on the record');
  }

  @IsTest
  static void shouldAskWhich_WhenCustomerHasSeveral() {
    Contact person = CH_TestData.createCustomer();
    CH_Complaint__c first = CH_TestData.createComplaint(person, 1, 9);
    Assert.isTrue(
      get(CH_TestData.PERSON_NAME)
        .complaintDetail.contains('Complaint: ' + first.Name),
      'One complaint is found by name'
    );
    CH_TestData.createComplaint(person, 1, 9);
    CH_GetComplaint.Result result = get(CH_TestData.ACCOUNT_NAME);
    Assert.isTrue(
      result.errorMessage.startsWith('More than one complaint fits: '),
      'Two complaints: ' + result.errorMessage
    );
    Assert.areEqual('', result.complaintDetail, 'No details');
  }

  @IsTest
  static void shouldSayNotFound_WhenReferenceFitsNothing() {
    for (
      String reference : new List<String>{
        'CMP-99999999',
        'Nobody Example',
        UserInfo.getUserId(),
        '%%'
      }
    ) {
      Assert.areEqual(
        CH_ComplaintFinder.NOT_FOUND,
        get(reference).errorMessage,
        'Reference: ' + reference
      );
    }
    Assert.isTrue(
      get(null).errorMessage.startsWith('Which complaint?'),
      'No reference'
    );
  }

  @IsTest
  static void shouldGetAll_WhenManyAreAsked() {
    List<String> references = new List<String>();
    for (
      CH_Complaint__c record : CH_TestData.createComplaints(
        CH_TestData.createManyPeople()
      )
    ) {
      references.add(record.Id);
    }
    Test.startTest();
    List<CH_GetComplaint.Result> results = getAll(references);
    Test.stopTest();
    Assert.areEqual(CH_TestData.BULK_SIZE, results.size(), 'One for each');
    for (CH_GetComplaint.Result result : results) {
      Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    }
  }

  // Tests can't create field history records, so only the wording is tested.
  @IsTest
  static void shouldWriteHistoryValuesPlainly_WhenTypesDiffer() {
    Assert.areEqual('blank', CH_GetComplaint.toText(null), 'No value');
    Assert.areEqual('Yes', CH_GetComplaint.toText(true), 'Checkbox');
    Assert.areEqual('New', CH_GetComplaint.toText('New'), 'Text');
    Assert.areEqual(
      '5 Jan 2026',
      CH_GetComplaint.toText(Date.newInstance(2026, 1, 5)),
      'Date'
    );
    Assert.areEqual(
      '5 Jan 2026',
      CH_GetComplaint.toText(Datetime.newInstanceGmt(2026, 1, 5)),
      'Date stored with a time'
    );
  }
}
