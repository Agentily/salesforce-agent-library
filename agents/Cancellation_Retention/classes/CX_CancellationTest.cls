@isTest
private class CX_CancellationTest {
  @TestSetup
  static void setup() {
    List<Contact> contacts = new List<Contact>{
      new Contact(LastName = 'Owner', Email = 'owner@example.com'),
      new Contact(LastName = 'Other', Email = 'other@example.com'),
      new Contact(LastName = 'Nothing', Email = 'nothing@example.com')
    };
    // Salesforce accepts an asset only for a contact that has an account.
    List<Account> accounts = new List<Account>();
    for (Contact c : contacts) {
      accounts.add(new Account(Name = 'Example ' + c.LastName));
    }
    insert accounts;
    for (Integer i = 0; i < contacts.size(); i++) {
      contacts[i].AccountId = accounts[i].Id;
    }
    insert contacts;
    insert new List<Asset>{
      new Asset(Name = 'Basic Plan', ContactId = contacts[0].Id),
      new Asset(Name = 'Premium Plan', ContactId = contacts[0].Id),
      new Asset(
        Name = 'Old Plan',
        ContactId = contacts[0].Id,
        Status = 'Obsolete'
      ),
      new Asset(Name = 'Private Plan', ContactId = contacts[1].Id)
    };
  }

  private static Id contactId(String lastName) {
    return [SELECT Id FROM Contact WHERE LastName = :lastName].Id;
  }

  private static Id assetId(String name) {
    return [SELECT Id FROM Asset WHERE Name = :name LIMIT 1].Id;
  }

  private static CX_FindItem.Result find(
    String contactId,
    String itemName,
    Boolean acceptUnlisted
  ) {
    CX_FindItem.Request req = new CX_FindItem.Request();
    req.contactId = contactId;
    req.itemName = itemName;
    req.acceptUnlisted = acceptUnlisted;
    return CX_FindItem.execute(new List<CX_FindItem.Request>{ req })[0];
  }

  private static CX_FindOffer.Result offer(
    String contactId,
    String reasonCode,
    Boolean alreadyOffered
  ) {
    CX_FindOffer.Request req = new CX_FindOffer.Request();
    req.contactId = contactId;
    req.itemId = assetId('Basic Plan');
    req.itemName = 'Basic Plan';
    req.reasonCode = reasonCode;
    req.reasonText = 'It costs too much';
    req.alreadyOffered = alreadyOffered;
    return CX_FindOffer.execute(new List<CX_FindOffer.Request>{ req })[0];
  }

  private static CX_SubmitRequest.Request request(
    String contactId,
    String choice,
    String itemId
  ) {
    CX_SubmitRequest.Request req = new CX_SubmitRequest.Request();
    req.contactId = contactId;
    req.choice = choice;
    req.itemId = itemId;
    req.itemName = 'Basic Plan';
    req.reasonCode = 'price';
    req.reasonText = 'It costs too much';
    return req;
  }

  private static CX_SubmitRequest.Result submit(CX_SubmitRequest.Request req) {
    return CX_SubmitRequest.execute(
      new List<CX_SubmitRequest.Request>{ req }
    )[0];
  }

  private static CX_Offer__mdt offerRecord(
    String name,
    String reason,
    String text,
    Boolean active
  ) {
    return new CX_Offer__mdt(
      DeveloperName = name,
      Reason__c = reason,
      Offer_Text__c = text,
      Active__c = active
    );
  }

  @isTest
  static void listsOnlyOwnCurrentItems() {
    String items = find(contactId('Owner'), '', false).itemList;
    Assert.areEqual('Basic Plan; Premium Plan', items);
    Assert.areEqual(
      'none on file',
      find(contactId('Nothing'), null, false).itemList
    );
  }

  @isTest
  static void matchesByNameAndRejectsUnclearNames() {
    Id owner = contactId('Owner');
    CX_FindItem.Result res = find(owner, 'premium', false);
    Assert.isTrue(res.isSuccess);
    Assert.areEqual('Premium Plan', res.checkedName);
    Assert.areEqual(assetId('Premium Plan'), res.itemId);
    CX_FindItem.Result unclear = find(owner, 'plan', false);
    Assert.isFalse(unclear.isSuccess, 'Two items contain "plan"');
    Assert.isTrue(unclear.notFound);
  }

  @isTest
  static void otherCustomersItemIsNeverMatched() {
    Id owner = contactId('Owner');
    Assert.isFalse(find(owner, 'Private Plan', false).isSuccess);
    CX_FindItem.Result words = find(owner, 'Private Plan', true);
    Assert.isTrue(words.isSuccess, 'Accepted as the customer\'s own words');
    Assert.areEqual('', words.itemId, 'Must not link to the other record');
  }

  @isTest
  static void unlistedItemNeverBlocksCancelling() {
    CX_FindItem.Result res = find(contactId('Nothing'), 'my box', false);
    Assert.isTrue(res.isSuccess);
    Assert.areEqual('my box', res.checkedName);
    CX_FindItem.Result all = find(contactId('Owner'), 'Everything', false);
    Assert.areEqual(CX_Requests.EVERYTHING, all.checkedName);
  }

  @isTest
  static void sameNamesAreToldApart() {
    Id owner = contactId('Owner');
    insert new List<Asset>{
      new Asset(Name = 'Router', ContactId = owner, SerialNumber = 'A1'),
      new Asset(Name = 'Router', ContactId = owner)
    };
    Assert.isFalse(find(owner, 'Router', false).isSuccess);
    Assert.isTrue(find(owner, 'Router (serial number A1)', false).isSuccess);
  }

  @isTest
  static void invalidContactGetsNothing() {
    for (String bad : new List<String>{ null, 'x', '003000000000000AAA' }) {
      Assert.areEqual('none on file', find(bad, 'Basic Plan', true).itemList);
      Assert.isFalse(find(bad, 'Basic Plan', true).isSuccess);
      Assert.isFalse(offer(bad, 'price', false).hasOffer);
      Assert.isFalse(submit(request(bad, 'cancel', null)).isSuccess);
    }
    Assert.areEqual(0, [SELECT COUNT() FROM Case]);
  }

  @isTest
  static void onlyApprovedOffersAreUsed() {
    Id owner = contactId('Owner');
    CX_Requests.testOffers = new List<CX_Offer__mdt>{
      offerRecord('Off', 'price', 'Inactive offer', false),
      offerRecord('Unfinished', 'price', '[DISCOUNT] off', true),
      offerRecord('Blank', 'price', null, true),
      offerRecord('Usage', 'usage', 'Pause for a month', true)
    };
    CX_FindOffer.Result res = offer(owner, 'PRICE', false);
    Assert.isFalse(res.hasOffer);
    Assert.areEqual('price', res.checkedReason);
    Assert.areEqual('other', offer(owner, 'made up', false).checkedReason);
    Assert.areEqual('usage', CX_Requests.reason('usage (rarely used)'));
    Assert.areEqual(
      'Pause for a month',
      offer(owner, 'usage', false).offerText
    );
    Assert.isFalse(offer(owner, 'usage', true).hasOffer, 'One offer only');
  }

  @isTest
  static void picksExactReasonThenOrderAndItem() {
    CX_Offer__mdt anyReason = offerRecord('Any', 'any', 'Any', true);
    anyReason.Order__c = 1;
    CX_Offer__mdt later = offerRecord('Later', 'price', 'Later', true);
    later.Order__c = 20;
    CX_Offer__mdt first = offerRecord('First', 'price', 'First', true);
    first.Order__c = 10;
    CX_Offer__mdt premium = offerRecord('Premium', 'price', 'Premium', true);
    premium.Order__c = 1;
    premium.Item_Name_Contains__c = 'premium';
    CX_Requests.testOffers = new List<CX_Offer__mdt>{
      anyReason,
      later,
      first,
      premium
    };
    Id owner = contactId('Owner');
    Assert.areEqual('First', offer(owner, 'price', false).offerText);
    Assert.areEqual('Any', offer(owner, 'moving', false).offerText);
    Assert.areEqual(
      'Premium',
      CX_Requests.offerFor('price', 'Premium Plan').Offer_Text__c
    );
  }

  @isTest
  static void logsCancellationOnce() {
    Id owner = contactId('Owner');
    Id asset = assetId('Basic Plan');
    CX_SubmitRequest.Request req = request(owner, 'cancel', asset);
    req.offerText = 'Half price';
    CX_SubmitRequest.Result res = submit(req);
    Assert.isTrue(res.isSuccess, res.message);
    Case c = [
      SELECT CaseNumber, ContactId, AssetId, Subject, Description
      FROM Case
    ];
    Assert.areEqual(owner, c.ContactId);
    Assert.areEqual(asset, c.AssetId);
    Assert.areEqual('Cancellation request: Basic Plan', c.Subject);
    Assert.isTrue(c.Description.contains('Offer declined: Half price'));
    Assert.isTrue(res.message.contains(c.CaseNumber));
    Assert.isTrue(res.message.contains('not cancelled yet'));

    Assert.isTrue(submit(req).message.contains('already logged'));
    Assert.areEqual(1, [SELECT COUNT() FROM Case]);
    CX_FindItem.Result again = find(owner, 'Basic Plan', false);
    Assert.isTrue(again.hasOpenRequest);
    Assert.areEqual(c.CaseNumber, again.openRequest);
    Assert.isFalse(find(owner, 'Premium Plan', false).hasOpenRequest);
  }

  @isTest
  static void closedRequestDoesNotBlockANewOne() {
    Id owner = contactId('Owner');
    CX_SubmitRequest.Request req = request(owner, 'cancel', null);
    req.reasonCode = null;
    req.reasonText = null;
    submit(req);
    Case c = [SELECT Id, Description FROM Case];
    Assert.isTrue(c.Description.contains('Reason: not given'));
    c.Status = 'Closed';
    update c;
    Assert.isFalse(submit(req).message.contains('already logged'));
    Assert.areEqual(2, [SELECT COUNT() FROM Case]);
  }

  @isTest
  static void cancellingEverythingCoversEachItem() {
    Id owner = contactId('Owner');
    CX_SubmitRequest.Request req = request(owner, 'cancel', null);
    req.itemName = CX_Requests.EVERYTHING;
    submit(req);
    Assert.isTrue(find(owner, 'Basic Plan', false).hasOpenRequest);
    Assert.isFalse(
      find(contactId('Other'), 'Private Plan', false).hasOpenRequest,
      'Another customer\'s request must not count'
    );
  }

  @isTest
  static void otherCustomersItemIsNotLogged() {
    CX_SubmitRequest.Result res = submit(
      request(contactId('Owner'), 'cancel', assetId('Private Plan'))
    );
    Assert.isFalse(res.isSuccess);
    Assert.areEqual(0, [SELECT COUNT() FROM Case]);
  }

  @isTest
  static void acceptedOfferMustStillBeApproved() {
    Id owner = contactId('Owner');
    CX_SubmitRequest.Request req = request(
      owner,
      'offer',
      assetId('Basic Plan')
    );
    req.offerText = 'Half price';
    CX_SubmitRequest.Result withdrawn = submit(req);
    Assert.isFalse(withdrawn.isSuccess);
    Assert.isTrue(withdrawn.message.contains('no longer available'));

    CX_Requests.testOffers = new List<CX_Offer__mdt>{
      offerRecord('Half', 'price', 'Half price', true)
    };
    Assert.isTrue(submit(req).isSuccess);
    Assert.isFalse(
      offer(owner, 'price', false).hasOffer,
      'No second offer while one is open'
    );
    Assert.isFalse(
      find(owner, 'Basic Plan', false).hasOpenRequest,
      'An accepted offer never blocks cancelling'
    );
    Assert.isTrue(submit(request(owner, 'cancel', req.itemId)).isSuccess);
    Assert.areEqual(
      1,
      [
        SELECT COUNT()
        FROM Case
        WHERE Subject LIKE 'Cancellation request:%'
      ]
    );
  }

  @isTest
  static void badInputLogsNothing() {
    Id owner = contactId('Owner');
    CX_SubmitRequest.Request noName = request(owner, 'cancel', null);
    noName.itemName = ' ';
    Assert.isFalse(submit(noName).isSuccess);
    Assert.isFalse(submit(request(owner, 'refund', null)).isSuccess);
    Assert.isFalse(submit(request(owner, null, null)).isSuccess);
    CX_SubmitRequest.Result res = submit(request(owner, 'cancel', 'bad-id'));
    Assert.isFalse(res.isSuccess);
    Assert.isTrue(res.message.contains('Nothing has changed'));
    Assert.areEqual(0, [SELECT COUNT() FROM Case]);
  }
}
