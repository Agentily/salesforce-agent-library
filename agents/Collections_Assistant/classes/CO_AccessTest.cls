/** Tests what users can do with, and without, the packaged permission set. */
@IsTest
private class CO_AccessTest {
  private static User createUserWith(String permissionSetName) {
    User person;
    // Users and records can't be created in one transaction, except this way.
    System.runAs(new User(Id = UserInfo.getUserId())) {
      person = CO_TestData.createUser(permissionSetName);
    }
    return person;
  }

  private static CO_PrepareReminder.Result prepare() {
    CO_PrepareReminder.Request request = new CO_PrepareReminder.Request();
    request.accountRef = CO_TestData.ACCOUNT_NAME;
    return CO_PrepareReminder.execute(
      new List<CO_PrepareReminder.Request>{ request }
    )[0];
  }

  private static CO_CheckPromise.Request askPromise() {
    CO_CheckPromise.Request request = new CO_CheckPromise.Request();
    request.accountRef = CO_TestData.ACCOUNT_NAME;
    request.amount = '40';
    request.promiseDate = String.valueOf(Date.today().addDays(5));
    return request;
  }

  @IsTest
  static void shouldSaveReminder_WhenUserHasPermissionSet() {
    User person = createUserWith(CO_TestData.ACCESS);
    Contact customer = CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME);
    CO_TestData.createInvoice(customer, 'INV', 10, 100);
    CO_TestData.giveCustomerTo(customer, person.Id);
    System.runAs(person) {
      CO_PrepareReminder.Result shown = prepare();
      Assert.isTrue(shown.isSuccess, 'Error: ' + shown.errorMessage);
      CO_SaveReminder.Request request = new CO_SaveReminder.Request();
      request.accountId = shown.accountId;
      request.confirmedProposal = shown.proposal;
      CO_SaveReminder.Result result = CO_SaveReminder.execute(
        new List<CO_SaveReminder.Request>{ request }
      )[0];
      Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    }
  }

  @IsTest
  static void shouldLogPromise_WhenUserHasPermissionSet() {
    User person = createUserWith(CO_TestData.ACCESS);
    Contact customer = CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME);
    CO_TestData.createInvoice(customer, 'INV', 10, 100);
    CO_TestData.giveCustomerTo(customer, person.Id);
    System.runAs(person) {
      CO_CheckPromise.Request asked = askPromise();
      CO_CheckPromise.Result shown = CO_CheckPromise.execute(
        new List<CO_CheckPromise.Request>{ asked }
      )[0];
      Assert.isTrue(shown.isSuccess, 'Error: ' + shown.errorMessage);
      CO_SavePromise.Request request = new CO_SavePromise.Request();
      request.accountId = shown.accountId;
      request.amount = asked.amount;
      request.currencyCode = shown.checkedCurrency;
      request.promiseDate = asked.promiseDate;
      request.confirmedSummary = shown.summary;
      CO_SavePromise.Result result = CO_SavePromise.execute(
        new List<CO_SavePromise.Request>{ request }
      )[0];
      Assert.isTrue(result.isSuccess, 'Error: ' + result.errorMessage);
    }
  }

  @IsTest
  static void shouldReadLists_WhenUserHasPermissionSet() {
    User person = createUserWith(CO_TestData.ACCESS);
    Contact customer = CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME);
    CO_TestData.createDispute(
      CO_TestData.createInvoice(customer, 'INV', 10, 100)
    );
    CO_TestData.giveCustomerTo(customer, person.Id);
    System.runAs(person) {
      CO_ListOverdue.Result listed = CO_ListOverdue.execute(
        new List<CO_ListOverdue.Request>{ new CO_ListOverdue.Request() }
      )[0];
      Assert.isTrue(listed.isSuccess, 'Error: ' + listed.errorMessage);
      CO_ExplainAccount.Request request = new CO_ExplainAccount.Request();
      request.accountRef = CO_TestData.ACCOUNT_NAME;
      CO_ExplainAccount.Result explained = CO_ExplainAccount.execute(
        new List<CO_ExplainAccount.Request>{ request }
      )[0];
      Assert.isTrue(explained.isSuccess, 'Error: ' + explained.errorMessage);
    }
  }

  @IsTest
  static void shouldKeepOutDispute_WhenUserMayNotSeeTheCase() {
    User person = createUserWith(CO_TestData.ACCESS);
    Contact customer = CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME);
    CO_TestData.createDispute(
      CO_TestData.createInvoice(customer, 'INV', 10, 100)
    );
    CO_TestData.giveCustomerTo(customer, person.Id);
    System.runAs(person) {
      Assert.isTrue(
        prepare().errorMessage.contains('Disputed invoices are never put'),
        'A dispute counts whoever owns the case'
      );
    }
  }

  @IsTest
  static void shouldHideInvoices_WhenNotShared() {
    User person = createUserWith(CO_TestData.ACCESS);
    CO_TestData.createInvoice(
      CO_TestData.createCustomer(CO_TestData.ACCOUNT_NAME),
      'INV',
      10,
      100
    );
    System.runAs(person) {
      CO_ListOverdue.Result listed = CO_ListOverdue.execute(
        new List<CO_ListOverdue.Request>{ new CO_ListOverdue.Request() }
      )[0];
      Assert.isTrue(
        listed.overdueList.contains('among those you can see: 0.'),
        'Invoices are private: ' + listed.overdueList
      );
    }
  }

  @IsTest
  static void shouldExplainPlainly_WhenUserHasNoAccess() {
    User person = createUserWith(null);
    System.runAs(person) {
      Assert.areEqual(
        CO_Rules.UNAVAILABLE,
        CO_ListOverdue.execute(
            new List<CO_ListOverdue.Request>{ new CO_ListOverdue.Request() }
          )[0]
          .errorMessage,
        'Priority list'
      );
      Assert.areEqual(
        CO_Rules.UNAVAILABLE,
        CO_ListPromises.execute(
            new List<CO_ListPromises.Request>{ new CO_ListPromises.Request() }
          )[0]
          .errorMessage,
        'Promises'
      );
      Assert.areEqual(
        CO_Rules.UNAVAILABLE,
        CO_ExplainAccount.execute(
            new List<CO_ExplainAccount.Request>{
              new CO_ExplainAccount.Request()
            }
          )[0]
          .errorMessage,
        'One account'
      );
    }
  }

  @IsTest
  static void shouldSaveNothing_WhenUserHasNoAccess() {
    User person = createUserWith(null);
    System.runAs(person) {
      Assert.areEqual(
        CO_Rules.UNAVAILABLE,
        prepare().errorMessage,
        'Reminder draft'
      );
      Assert.areEqual(
        CO_Rules.UNAVAILABLE,
        CO_CheckPromise.execute(
            new List<CO_CheckPromise.Request>{ askPromise() }
          )[0]
          .errorMessage,
        'Promise check'
      );
      Assert.isFalse(
        CO_SaveReminder.execute(
            new List<CO_SaveReminder.Request>{ new CO_SaveReminder.Request() }
          )[0]
          .isSuccess,
        'Reminder save'
      );
      Assert.isFalse(
        CO_SavePromise.execute(
            new List<CO_SavePromise.Request>{ new CO_SavePromise.Request() }
          )[0]
          .isSuccess,
        'Promise save'
      );
    }
  }
}
