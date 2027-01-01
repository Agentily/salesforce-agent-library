/** Tests the outreach status of an issue. */
@IsTest
private class PO_StatusTest {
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

  @IsTest
  static void shouldCountByReason_WhenShowingStatus() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      List<Contact> people = PO_TestData.createMatchingCustomers(3);
      PO_TestData.setOptOut(people[0], true);
      PO_TestData.save(PO_TestData.prepare('all', ''));
      String shown = PO_TestData.getStatus(PO_TestData.ISSUE_TITLE)
        .statusReport;
      assertHas(shown, 'Outreach records you can see: 3.');
      assertHas(shown, 'Prepared: 2');
      assertHas(shown, 'Skipped (opted out of email): 1');
      assertHas(shown, 'Bulk 1001: Prepared on ');
      assertHas(shown, 'This agent sent none of them.');
    }
  }

  @IsTest
  static void shouldListNewest_WhenThereAreManyRecords() {
    System.runAs(PO_TestData.getRunner()) {
      PO_TestData.createIssue();
      PO_TestData.createMatchingCustomers(31);
      PO_TestData.save(PO_TestData.prepare('all', ''));
      String shown = PO_TestData.getStatus(PO_TestData.ISSUE_TITLE)
        .statusReport;
      assertHas(shown, 'Prepared: 31');
      assertHas(shown, 'The newest 30 are listed here:');
    }
  }

  @IsTest
  static void shouldSayNotFound_WhenStatusIssueIsUnknown() {
    System.runAs(PO_TestData.getRunner()) {
      Assert.isFalse(
        PO_TestData.getStatus('Unknown issue').isSuccess,
        'There is no such issue'
      );
    }
  }
}
