/** Creates the records and requests used by the Warranty_Registration tests. */
@IsTest
public with sharing class WP_TestData {
  public static final Integer BULK_SIZE = 251;
  public static final String ACCESS = 'WP_Warranty_Registration_Access';
  public static final String PRODUCT_NAME = 'Example Testkettle';
  public static final String PRODUCT_CODE = 'WPT-KETTLE-1';
  public static final String SERIAL = 'WPT-0001-A';
  public static final String PROBLEM = 'It no longer heats up.';
  public static final String INCLUDED = 'Faults in the heating element.';
  public static final String NOT_INCLUDED = 'Limescale.';

  /** Creates two customers and three catalogue products. Call it from @TestSetup. */
  public static void createBase() {
    Account company = new Account(Name = 'Alder Example Ltd');
    insert company;
    insert new List<Contact>{
      new Contact(
        FirstName = 'Ann',
        LastName = 'Example-Owner',
        Email = 'ann.owner@example.com',
        AccountId = company.Id
      ),
      new Contact(
        FirstName = 'Ben',
        LastName = 'Example-Other',
        Email = 'ben.other@example.com',
        AccountId = company.Id
      )
    };
    insert new List<Product2>{
      new Product2(
        Name = PRODUCT_NAME,
        ProductCode = PRODUCT_CODE,
        Family = 'Testkitchen',
        IsActive = true
      ),
      new Product2(
        Name = 'Example Testlamp Small',
        ProductCode = 'WPT-LAMP-S',
        IsActive = true
      ),
      new Product2(
        Name = 'Example Testlamp Large',
        ProductCode = 'WPT-LAMP-L',
        IsActive = true
      ),
      new Product2(
        Name = 'Example Testradio',
        ProductCode = 'WPT-RADIO',
        IsActive = false
      )
    };
  }

  /**
   * Finds the customer who owns the products.
   * @return The contact
   */
  public static Contact getOwner() {
    return getContact('Example-Owner');
  }

  /**
   * Finds another customer at the same account.
   * @return The contact
   */
  public static Contact getOther() {
    return getContact('Example-Other');
  }

  private static Contact getContact(String lastName) {
    return [
      SELECT Id, Name, AccountId
      FROM Contact
      WHERE LastName = :lastName
      LIMIT 1
    ];
  }

  /**
   * Finds a test product.
   * @param productCode Its code
   * @return The product
   */
  public static Product2 getProduct(String productCode) {
    return [
      SELECT Id, Name, ProductCode, Family
      FROM Product2
      WHERE ProductCode = :productCode
      LIMIT 1
    ];
  }

  /**
   * Replaces the warranty terms for one test, so the terms in the org do not matter.
   * @param terms The terms to use
   */
  public static void useTerms(List<WP_Warranty_Term__mdt> terms) {
    WP_WarrantyTerms.terms = terms;
  }

  /** Sets one 12-month term for the test kettle. */
  public static void useKettleTerm() {
    useTerms(
      new List<WP_Warranty_Term__mdt>{ createTerm(PRODUCT_CODE, null, 12) }
    );
  }

  /**
   * Builds a term. Nothing is saved.
   * @param productCode Product code, or null
   * @param family Product family, or null
   * @param months Months of cover
   * @return The term
   */
  public static WP_Warranty_Term__mdt createTerm(
    String productCode,
    String family,
    Integer months
  ) {
    return new WP_Warranty_Term__mdt(
      DeveloperName = 'T' + productCode + family + months,
      Product_Code__c = productCode,
      Product_Family__c = family,
      Months__c = months,
      Included__c = INCLUDED,
      Not_Included__c = NOT_INCLUDED
    );
  }

  /**
   * Creates a registered kettle.
   * @param customerId The contact that owns it, or null
   * @param serialNumber Its serial number
   * @param purchaseDate Its purchase date
   * @return The asset
   */
  public static Asset createKettle(
    Id customerId,
    String serialNumber,
    Date purchaseDate
  ) {
    Product2 kettle = getProduct(PRODUCT_CODE);
    Asset record = new Asset(
      Name = kettle.Name,
      Product2Id = kettle.Id,
      ContactId = customerId,
      AccountId = getOwner().AccountId,
      SerialNumber = serialNumber,
      PurchaseDate = purchaseDate
    );
    insert record;
    return record;
  }

  /**
   * Creates a user who has almost no access.
   * @param permissionSetName Permission set to assign, or null for none
   * @return A user with minimum access
   */
  public static User createUser(String permissionSetName) {
    Id profileId = [
      SELECT Id
      FROM Profile
      WHERE Name IN ('Minimum Access - Salesforce', 'Standard User')
      ORDER BY Name
      LIMIT 1
    ]
    .Id;
    String unique = UserInfo.getOrganizationId() + Crypto.getRandomInteger();
    User person = new User(
      LastName = 'Agent Example',
      Alias = 'wptest',
      Email = 'wp.agent@example.com',
      Username = 'wp.agent.' + unique + '@example.com',
      ProfileId = profileId,
      TimeZoneSidKey = UserInfo.getTimeZone().getID(),
      LocaleSidKey = 'en_GB',
      LanguageLocaleKey = 'en_US',
      EmailEncodingKey = 'UTF-8'
    );
    // Users and records can't be created in one transaction, except this way.
    System.runAs(new User(Id = UserInfo.getUserId())) {
      insert person;
      if (permissionSetName != null) {
        insert new PermissionSetAssignment(
          AssigneeId = person.Id,
          PermissionSetId = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = :permissionSetName
          ]
          .Id
        );
      }
    }
    return person;
  }

  /**
   * Builds a registration check.
   * @param customerId The verified contact
   * @param product Product name or code
   * @param serialNumber Serial number
   * @param purchaseDate Purchase date, yyyy-MM-dd
   * @return The request
   */
  public static WP_CheckRegistration.Request askRegistration(
    String customerId,
    String product,
    String serialNumber,
    String purchaseDate
  ) {
    WP_CheckRegistration.Request request = new WP_CheckRegistration.Request();
    request.contactId = customerId;
    request.product = product;
    request.serialNumber = serialNumber;
    request.purchaseDate = purchaseDate;
    return request;
  }

  /**
   * Builds the save request for a checked registration, as the agent does.
   * @param customerId The verified contact
   * @param checked The result of the check
   * @return The request
   */
  public static WP_RegisterProduct.Request askSave(
    String customerId,
    WP_CheckRegistration.Result checked
  ) {
    WP_RegisterProduct.Request request = new WP_RegisterProduct.Request();
    request.contactId = customerId;
    request.productId = checked.productId;
    request.serialNumber = checked.checkedSerial;
    request.purchaseDate = checked.checkedDate;
    request.confirmedSummary = checked.summary;
    return request;
  }

  /**
   * Builds a claim check.
   * @param customerId The verified contact
   * @param productRef Number in the list or serial number
   * @param problem What is wrong
   * @return The request
   */
  public static WP_CheckClaim.Request askClaim(
    String customerId,
    String productRef,
    String problem
  ) {
    WP_CheckClaim.Request request = new WP_CheckClaim.Request();
    request.contactId = customerId;
    request.productRef = productRef;
    request.problem = problem;
    return request;
  }

  /**
   * Builds the save request for a checked claim, as the agent does.
   * @param customerId The verified contact
   * @param checked The result of the check
   * @return The request
   */
  public static WP_OpenClaim.Request askOpen(
    String customerId,
    WP_CheckClaim.Result checked
  ) {
    WP_OpenClaim.Request request = new WP_OpenClaim.Request();
    request.contactId = customerId;
    request.assetId = checked.assetId;
    request.problem = checked.checkedProblem;
    request.confirmedSummary = checked.summary;
    return request;
  }
}
