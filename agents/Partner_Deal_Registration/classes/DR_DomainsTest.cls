/** Tests how web domains and company names are made comparable. */
@IsTest
private class DR_DomainsTest {
  private static String getRefusal(String value) {
    try {
      DR_Domains.toCustomerDomain(value);
      return null;
    } catch (DR_Rules.RefusalException refusal) {
      return refusal.getMessage();
    }
  }

  @IsTest
  static void shouldGiveSameDomain_WhenWrittenDifferently() {
    DR_TestData.useFixedSettings();
    for (
      String written : new List<String>{
        'customer.example',
        '  WWW.Customer.Example  ',
        'https://www.customer.example/products?x=1#top',
        'HTTP://customer.example:8080',
        '//www2.customer.example/',
        'customer.example.'
      }
    ) {
      Assert.areEqual(
        'customer.example',
        DR_Domains.toCustomerDomain(written),
        'Written as ' + written
      );
    }
  }

  @IsTest
  static void shouldTakePartAfterAt_WhenGivenEmailAddress() {
    DR_TestData.useFixedSettings();
    Assert.areEqual(
      'example.com',
      DR_Domains.toCustomerDomain('Someone@Example.com'),
      'Email address'
    );
    Assert.areEqual(
      'example.com',
      DR_Domains.toCustomerDomain('https://someone@example.com/a'),
      'Web address with a sign-in name'
    );
  }

  @IsTest
  static void shouldKeepWww_WhenItIsTheDomainItself() {
    DR_TestData.useFixedSettings();
    Assert.areEqual(
      'www.example',
      DR_Domains.toCustomerDomain('www.example'),
      'Only a www in front of a whole domain is removed'
    );
  }

  @IsTest
  static void shouldGiveNull_WhenCustomerHasNoWebsite() {
    DR_TestData.useFixedSettings();
    Assert.isNull(DR_Domains.toCustomerDomain('None'), 'None is an answer');
    Assert.isNull(
      DR_Domains.toCustomerDomain('no website'),
      'No website is an answer'
    );
  }

  @IsTest
  static void shouldRefuse_WhenDomainIsNotValid() {
    DR_TestData.useFixedSettings();
    for (
      String written : new List<String>{
        'customer',
        '10.0.0.1',
        'custo mer.example',
        '%.example',
        'a_b.example',
        '-customer.example',
        'customer..example',
        'x\' OR Name != \'.example',
        'c'.repeat(64) + '.example',
        'https://'
      }
    ) {
      Assert.isTrue(
        getRefusal(written)?.startsWith('The customer\'s web domain') == true,
        'Not a domain: ' + written
      );
    }
  }

  @IsTest
  static void shouldRefuse_WhenDomainIsSharedByMany() {
    DR_TestData.useFixedSettings();
    Assert.isTrue(
      getRefusal('https://www.FreeMail.example/')
        ?.startsWith('freemail[.]example is used by many') == true,
      'A free email service is not a customer'
    );
  }

  @IsTest
  static void shouldAcceptOwnPart_WhenSiteIsOnWebsiteBuilder() {
    DR_TestData.useFixedSettings();
    Assert.areEqual(
      'shop.builder.example',
      DR_Domains.toCustomerDomain('shop.builder.example'),
      'This part belongs to one customer'
    );
    Assert.areEqual(
      'shop.builder.example',
      DR_Domains.getRoot('shop.builder.example'),
      'Other sites on the builder are not related'
    );
  }

  @IsTest
  static void shouldStopAtCountryEnding_WhenFindingRoot() {
    DR_TestData.useFixedSettings();
    Assert.areEqual(
      'customer.co.example',
      DR_Domains.getRoot('a.b.customer.co.example'),
      'co.example is shared'
    );
  }

  @IsTest
  static void shouldCompareWholeLabels_WhenRelatingDomains() {
    Assert.isTrue(
      DR_Domains.areRelated('shop.customer.example', 'customer.example'),
      'Subdomain'
    );
    Assert.isTrue(
      DR_Domains.areRelated('customer.example', 'shop.customer.example'),
      'Other way round'
    );
    Assert.isFalse(
      DR_Domains.areRelated('mycustomer.example', 'customer.example'),
      'Only looks alike'
    );
    Assert.isFalse(
      DR_Domains.areRelated(null, 'customer.example'),
      'No domain relates to nothing'
    );
  }

  @IsTest
  static void shouldIgnoreLegalForm_WhenMakingNameKey() {
    Assert.areEqual(
      'example trading',
      DR_Deal.toKey(' Example-Trading Co., Ltd. '),
      'Two legal forms at the end'
    );
    Assert.areEqual('limited', DR_Deal.toKey('Limited'), 'The whole name');
    Assert.areEqual('', DR_Deal.toKey('%%__'), 'No letters');
  }

  @IsTest
  static void shouldReadWholeList_WhenSettingsArePackaged() {
    Set<String> sharedDomains = DR_Rules.getSharedDomains();
    Assert.isNotNull(DR_Rules.getMaxChecksPerDay(), 'The limit has a value');
    Assert.isTrue(
      String.join(new List<String>(sharedDomains), ',').length() > 255 ||
        sharedDomains.size() < 20,
      'A long list is not cut at 255 characters'
    );
  }
}
