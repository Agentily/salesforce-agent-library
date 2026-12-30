@isTest
private class LN_LeadActionsTest {
  @TestSetup
  static void setup() {
    insert new List<Lead>{
      new Lead(
        LastName = 'Active',
        Company = 'Acme',
        Email = 'lead@example.com'
      ),
      new Lead(
        LastName = 'OptedOut',
        Company = 'Acme',
        Email = 'out@example.com',
        HasOptedOutOfEmail = true
      )
    };
  }
  /** The running user with the packaged permission set, as in a real org. */
  private static User agentUser() {
    User me = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
    System.runAs(me) {
      Id permSetId = [
        SELECT Id
        FROM PermissionSet
        WHERE Name = 'LN_Lead_Nurturing_Access'
      ]
      .Id;
      // The user may already have it, for example after following the README.
      if (
        [
          SELECT COUNT()
          FROM PermissionSetAssignment
          WHERE AssigneeId = :me.Id AND PermissionSetId = :permSetId
        ] == 0
      ) {
        insert new PermissionSetAssignment(
          AssigneeId = me.Id,
          PermissionSetId = permSetId
        );
      }
    }
    return me;
  }
  private static Lead getLead(String name) {
    return [
      SELECT Id, Status, OwnerId, LN_Nurture_Score__c
      FROM Lead
      WHERE LastName = :name
    ];
  }

  @isTest
  static void lookupStatusAndScore() {
    System.runAs(agentUser()) {
      Lead ld = getLead('Active');
      LN_LookupLead.Request look = new LN_LookupLead.Request();
      look.leadId = ld.Id;
      LN_LookupLead.Request missing = new LN_LookupLead.Request();
      List<LN_LookupLead.Result> found = LN_LookupLead.execute(
        new List<LN_LookupLead.Request>{ look, missing }
      );
      Assert.isTrue(found[0].isSuccess);
      Assert.isFalse(found[1].isSuccess);

      LN_SetLeadStatus.Request st = new LN_SetLeadStatus.Request();
      st.leadId = ld.Id;
      st.status = ld.Status;
      Assert.isTrue(
        LN_SetLeadStatus.execute(new List<LN_SetLeadStatus.Request>{ st })[0]
          .isSuccess
      );
      LN_SetLeadStatus.Request noLead = new LN_SetLeadStatus.Request();
      Assert.isFalse(
        LN_SetLeadStatus.execute(
            new List<LN_SetLeadStatus.Request>{ noLead }
          )[0]
          .isSuccess
      );

      LN_RecalcScore.Request sc = new LN_RecalcScore.Request();
      sc.leadId = ld.Id;
      sc.scoreDelta = '10';
      Assert.areEqual(
        '10',
        LN_RecalcScore.execute(new List<LN_RecalcScore.Request>{ sc })[0]
          .updatedScore
      );
      sc.scoreDelta = 'lots';
      Assert.isFalse(
        LN_RecalcScore.execute(new List<LN_RecalcScore.Request>{ sc })[0]
          .isSuccess
      );
      Assert.areEqual(10, getLead('Active').LN_Nurture_Score__c);
    }
  }

  /** A user who skipped the permission set gets a reason, not a crash. */
  @isTest
  static void scoreChangeWithoutAccessIsReported() {
    Id leadId = getLead('Active').Id;
    Profile p = [
      SELECT Id
      FROM Profile
      WHERE Name IN ('Chatter Free User', 'Standard User')
      ORDER BY Name
      LIMIT 1
    ];
    String unique = 'ln' + Datetime.now().getTime() + '@example.com';
    User noAccess = new User(
      ProfileId = p.Id,
      LastName = 'NoAccess',
      Alias = 'lnnoacc',
      Email = unique,
      Username = unique,
      TimeZoneSidKey = 'GMT',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US'
    );
    System.runAs(noAccess) {
      LN_RecalcScore.Request sc = new LN_RecalcScore.Request();
      sc.leadId = leadId;
      sc.scoreDelta = '5';
      LN_RecalcScore.Result res = LN_RecalcScore.execute(
        new List<LN_RecalcScore.Request>{ sc }
      )[0];
      Assert.isFalse(res.isSuccess);
      Assert.isTrue(res.errorMessage.contains('Nurture Score'));
    }
    Assert.isNull(getLead('Active').LN_Nurture_Score__c);
  }

  @isTest
  static void activitiesAreLoggedAndFetched() {
    Lead ld = getLead('Active');
    LN_LogActivity.Request log = new LN_LogActivity.Request();
    log.leadId = ld.Id;
    log.subject = 'Notes';
    log.comments = 'Budget confirmed';
    Assert.isTrue(
      LN_LogActivity.execute(new List<LN_LogActivity.Request>{ log })[0]
        .isSuccess
    );
    LN_SaveNote.Request note = new LN_SaveNote.Request();
    note.leadId = ld.Id;
    note.summary = 'Good fit';
    Assert.isTrue(
      LN_SaveNote.execute(new List<LN_SaveNote.Request>{ note })[0].isSuccess
    );
    LN_CreateTask.Request task = new LN_CreateTask.Request();
    task.leadId = ld.Id;
    task.dueDate = 'not-a-date';
    Assert.isTrue(
      LN_CreateTask.execute(new List<LN_CreateTask.Request>{ task })[0]
        .isSuccess
    );
    LN_FetchActivities.Request f = new LN_FetchActivities.Request();
    f.leadId = ld.Id;
    String text = LN_FetchActivities.execute(
        new List<LN_FetchActivities.Request>{ f }
      )[0]
      .activities;
    Assert.isTrue(
      text.contains('Budget confirmed') && text.contains('Good fit')
    );
  }

  @isTest
  static void bookedTimeIsTheRequestedTimeAndBlocksTheSlot() {
    Lead ld = getLead('Active');
    // Next Monday, so the slot is always on a weekday.
    Date monday = Date.today().addDays(7);
    while (Math.mod(Date.newInstance(1900, 1, 7).daysBetween(monday), 7) != 1) {
      monday = monday.addDays(1);
    }
    Datetime start = Datetime.newInstance(monday, Time.newInstance(9, 0, 0, 0));
    String stamp = start.format('yyyy-MM-dd HH:mm');
    LN_CheckCalendar.Request cal = new LN_CheckCalendar.Request();
    cal.fromDate = start.format('yyyy-MM-dd');
    LN_CheckCalendar.Result before = LN_CheckCalendar.execute(
      new List<LN_CheckCalendar.Request>{ cal }
    )[0];
    Assert.isTrue(
      before.availability.contains(stamp),
      'Slots: ' + before.availability + before.errorMessage
    );

    LN_BookMeeting.Request book = new LN_BookMeeting.Request();
    book.leadId = ld.Id;
    book.startTime = stamp;
    LN_BookMeeting.Result booked = LN_BookMeeting.execute(
      new List<LN_BookMeeting.Request>{ book }
    )[0];
    Assert.isTrue(booked.isSuccess, 'Booking: ' + booked.errorMessage);
    Assert.areEqual(
      start,
      [SELECT StartDateTime FROM Event WHERE Id = :booked.eventId].StartDateTime
    );
    Assert.isFalse(
      LN_CheckCalendar.execute(new List<LN_CheckCalendar.Request>{ cal })[0]
        .availability.contains(stamp),
      'A booked slot must not be offered again'
    );
  }

  @isTest
  static void invalidMeetingTimesAreRejected() {
    LN_BookMeeting.Request bad = new LN_BookMeeting.Request();
    bad.startTime = 'next Tuesday';
    LN_BookMeeting.Request past = new LN_BookMeeting.Request();
    past.startTime = '2020-01-01 09:00';
    for (
      LN_BookMeeting.Result r : LN_BookMeeting.execute(
        new List<LN_BookMeeting.Request>{ bad, past }
      )
    ) {
      Assert.isFalse(r.isSuccess);
    }
    Assert.areEqual(0, [SELECT COUNT() FROM Event]);
  }

  @isTest
  static void optedOutLeadIsNeverEmailed() {
    System.runAs(agentUser()) {
      LN_SendEmail.Request r = new LN_SendEmail.Request();
      r.leadId = getLead('OptedOut').Id;
      r.subject = 'Hi';
      r.body = 'Hello';
      LN_SendEmail.Request ok = new LN_SendEmail.Request();
      ok.leadId = getLead('Active').Id;
      ok.subject = 'Hi';
      ok.body = 'Hello';
      List<LN_SendEmail.Result> res = LN_SendEmail.execute(
        new List<LN_SendEmail.Request>{ r, ok }
      );
      Assert.isFalse(res[0].isSuccess);
      Assert.isTrue(res[0].errorMessage.contains('opted out'));
      // Delivery depends on the org's email deliverability setting.
      Assert.isTrue(res[1].isSuccess || res[1].errorMessage != null);
    }
  }

  @isTest
  static void ownerAssignmentReportsFailure() {
    Lead ld = getLead('Active');
    LN_AssignOwner.Request good = new LN_AssignOwner.Request();
    good.leadId = ld.Id;
    good.ownerId = UserInfo.getUserId();
    LN_AssignOwner.Request bad = new LN_AssignOwner.Request();
    bad.leadId = ld.Id;
    bad.ownerId = 'someone in sales';
    Assert.isTrue(
      LN_AssignOwner.execute(new List<LN_AssignOwner.Request>{ good })[0]
        .isSuccess
    );
    Assert.isFalse(
      LN_AssignOwner.execute(new List<LN_AssignOwner.Request>{ bad })[0]
        .isSuccess
    );
  }

  @isTest
  static void missingLeadOrAddressIsReported() {
    Lead noEmail = new Lead(LastName = 'NoEmail', Company = 'Acme');
    insert noEmail;
    System.runAs(agentUser()) {
      LN_SendEmail.Request unknown = new LN_SendEmail.Request();
      unknown.leadId = '00Q000000000000AAA';
      LN_SendEmail.Request blank = new LN_SendEmail.Request();
      blank.leadId = noEmail.Id;
      List<LN_SendEmail.Result> res = LN_SendEmail.execute(
        new List<LN_SendEmail.Request>{ unknown, blank }
      );
      Assert.isTrue(res[0].errorMessage.contains('not found'));
      Assert.isTrue(res[1].errorMessage.contains('no email address'));
    }
  }

  @isTest
  static void unfilledPlaceholderIsNeverSent() {
    System.runAs(agentUser()) {
      LN_SendEmail.Request draft = new LN_SendEmail.Request();
      draft.leadId = getLead('Active').Id;
      draft.subject = 'Hello';
      draft.body = 'Thank you.\n\n[Your name]';
      LN_SendEmail.Result res = LN_SendEmail.execute(
        new List<LN_SendEmail.Request>{ draft }
      )[0];
      Assert.isFalse(res.isSuccess);
      Assert.isTrue(res.errorMessage.contains('square brackets'));
      Assert.areEqual(0, Limits.getEmailInvocations());
    }
  }

  @isTest
  static void missingLeadHasNoActivitySummary() {
    Lead ld = new Lead(LastName = 'Deleted', Company = 'Example');
    insert ld;
    delete ld;
    LN_FetchActivities.Request f = new LN_FetchActivities.Request();
    f.leadId = ld.Id;
    LN_FetchActivities.Result res = LN_FetchActivities.execute(
      new List<LN_FetchActivities.Request>{ f }
    )[0];
    Assert.isFalse(res.isSuccess);
    Assert.isTrue(res.errorMessage.contains('Lead not found'));
  }
}
