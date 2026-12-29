@isTest
private class CR_CaseLookupTest {
  @TestSetup
  static void setup() {
    List<Contact> contacts = new List<Contact>{
      new Contact(LastName = 'Owner', Email = 'owner@example.com'),
      new Contact(LastName = 'Other', Email = 'other@example.com')
    };
    insert contacts;
    Case c = new Case(
      Subject = 'Portal error',
      Status = 'New',
      ContactId = contacts[0].Id
    );
    insert c;
    insert new List<CaseComment>{
      new CaseComment(
        ParentId = c.Id,
        CommentBody = 'We are looking into it.',
        IsPublished = true
      ),
      new CaseComment(
        ParentId = c.Id,
        CommentBody = 'INTERNAL ONLY',
        IsPublished = false
      )
    };
  }

  private static CR_CaseLookup.Result run(String contactId, String num) {
    CR_CaseLookup.Request req = new CR_CaseLookup.Request();
    req.contactId = contactId;
    req.caseNumber = num;
    return CR_CaseLookup.execute(new List<CR_CaseLookup.Request>{ req })[0];
  }

  @isTest
  static void ownerSeesPublishedCommentsOnly() {
    Case c = [SELECT CaseNumber, ContactId FROM Case LIMIT 1];
    CR_CaseLookup.Result res = run(c.ContactId, c.CaseNumber);
    Assert.isTrue(res.isSuccess, 'Owner should get the case');
    Assert.isTrue(res.caseDetails.contains('We are looking into it.'));
    Assert.isFalse(
      res.caseDetails.contains('INTERNAL ONLY'),
      'Internal comments must never reach the customer'
    );
  }

  @isTest
  static void otherCustomerCannotReadCase() {
    Case c = [SELECT CaseNumber FROM Case LIMIT 1];
    Contact other = [SELECT Id FROM Contact WHERE LastName = 'Other'];
    CR_CaseLookup.Result denied = run(other.Id, c.CaseNumber);
    CR_CaseLookup.Result missing = run(other.Id, '99999999');
    Assert.isFalse(denied.isSuccess, 'Must not return another customer case');
    Assert.isNull(denied.caseDetails);
    Assert.areEqual(
      missing.errorMessage,
      denied.errorMessage,
      'Messages must not reveal that the case exists'
    );
  }

  @isTest
  static void blankOrInvalidContactIsRejected() {
    Case c = [SELECT CaseNumber FROM Case LIMIT 1];
    Assert.isFalse(run(null, c.CaseNumber).isSuccess);
    Assert.isFalse(run('not-an-id', c.CaseNumber).isSuccess);
  }
}
