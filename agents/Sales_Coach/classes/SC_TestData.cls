/** Builds content, calls and users for the Sales_Coach tests. */
@IsTest
public with sharing class SC_TestData {
  public static final String ACCESS = 'SC_Sales_Coach_Access';
  public static final String SCENARIO = 'First';
  public static final String SECOND_SCENARIO = 'Second';
  public static final String OPENING_QUOTE = 'My name is Alex from Example';
  public static final String PARTLY_QUOTE = 'Shall we talk again soon';
  // Longer than 255 characters, to prove that long text is not cut.
  public static final String LONG_TEXT = 'Good detail. '.repeat(40).trim();

  /** Replaces the org's practice content with known content. */
  public static void useContent() {
    SC_Playbook.scenarios = new List<SC_Scenario__mdt>{
      buildScenario(SCENARIO, 'First call', true),
      buildScenario(SECOND_SCENARIO, 'Second call', false)
    };
    SC_Playbook.criteria = new List<SC_Criterion__mdt>{
      new SC_Criterion__mdt(
        DeveloperName = 'Opening',
        MasterLabel = 'Opening',
        Good_Looks_Like__c = LONG_TEXT,
        Sample__c = true
      ),
      new SC_Criterion__mdt(
        DeveloperName = 'Next_Step',
        MasterLabel = 'Next step',
        Good_Looks_Like__c = 'Proposes a date.',
        Sample__c = false
      ),
      new SC_Criterion__mdt(
        DeveloperName = 'Questions',
        MasterLabel = 'Questions',
        Good_Looks_Like__c = 'Asks open questions.',
        Sample__c = false
      )
    };
    SC_Playbook.facts = new List<SC_Product_Fact__mdt>{
      new SC_Product_Fact__mdt(
        DeveloperName = 'Trial',
        MasterLabel = 'Trial',
        Fact__c = 'The trial lasts 30 days.',
        Sample__c = false
      )
    };
  }

  private static SC_Scenario__mdt buildScenario(
    String key,
    String title,
    Boolean isSample
  ) {
    return new SC_Scenario__mdt(
      DeveloperName = key,
      MasterLabel = title,
      Summary__c = 'A short call.',
      Seller_Goal__c = 'Agree on a next step.',
      Buyer_Name__c = 'Dana Sample',
      Buyer_Profile__c = LONG_TEXT,
      Opening_Line__c = 'Hello?',
      Objections__c = 'Too expensive.\r\n\r\nNo time.',
      Sample__c = isSample
    );
  }

  /** A log with two messages from the seller and one objection. */
  public static String buildTranscript() {
    return 'Seller 1: Hello Dana! ' +
      OPENING_QUOTE +
      '.\nSeller 2: ' +
      PARTLY_QUOTE +
      '?\nBuyer objection after message 2: Too expensive.';
  }

  /** Ratings with one criterion at each level. */
  public static String buildRatings() {
    return JSON.serialize(
      new List<Map<String, String>>{
        buildRating('Opening', 'Shown', OPENING_QUOTE),
        buildRating('Next_Step', 'Partly shown', PARTLY_QUOTE),
        buildRating('Questions', 'Not shown', '')
      }
    );
  }

  /** One rating as the model sends it. */
  public static Map<String, String> buildRating(
    String criterion,
    String level,
    String quote
  ) {
    return new Map<String, String>{
      'criterion' => criterion,
      'level' => level,
      'quote' => quote
    };
  }

  /** A complete assessed call, ready for the question. */
  public static SC_PracticeRecord buildPractice() {
    SC_PracticeRecord practice = new SC_PracticeRecord();
    practice.scenarioKey = SCENARIO;
    practice.practiceId = UUID.randomUUID().toString();
    practice.transcript = buildTranscript();
    practice.ratings = buildRatings();
    practice.strength = 'You opened clearly.';
    practice.nextStep = 'Propose a date.';
    practice.saveScope = 'full';
    return practice;
  }

  /** An assessed call with the text the seller agreed to. */
  public static SC_PracticeRecord buildConfirmedPractice() {
    SC_PracticeRecord practice = buildPractice();
    practice.confirmedProposal = SC_SessionBuilder.build(practice).proposal;
    return practice;
  }

  /** A saved session with one level for each of two criteria. */
  public static SC_Practice_Session__c buildSession(
    String scenarioKey,
    Date day,
    String openingLevel,
    String questionsLevel
  ) {
    List<String> levels = new List<String>{ openingLevel, questionsLevel };
    Map<String, Integer> counts = new Map<String, Integer>{
      'Shown' => 0,
      'Partly shown' => 0,
      'Not shown' => 0
    };
    for (String level : levels) {
      counts.put(level, counts.get(level) + 1);
    }
    return new SC_Practice_Session__c(
      Scenario__c = scenarioKey + ' call',
      Scenario_Key__c = scenarioKey,
      Practised_On__c = day,
      Shown_Count__c = counts.get('Shown'),
      Partly_Shown_Count__c = counts.get('Partly shown'),
      Not_Shown_Count__c = counts.get('Not shown'),
      Levels__c = 'Opening | Opening | ' +
        openingLevel +
        '\nQuestions | Questions | ' +
        questionsLevel,
      Save_Key__c = UUID.randomUUID().toString()
    );
  }

  /** Inserts a seller with minimum access, and the permission set only if asked. */
  public static User createSeller(String name, Boolean hasAccess) {
    String username =
      name +
      Crypto.getRandomInteger() +
      '@salescoach.example.com';
    User seller = new User(
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name = 'Minimum Access - Salesforce'
      ]
      .Id,
      Username = username,
      Email = username,
      Alias = name.left(8),
      LastName = 'Test ' + name,
      TimeZoneSidKey = 'Europe/London',
      LocaleSidKey = 'en_GB',
      LanguageLocaleKey = 'en_US',
      EmailEncodingKey = 'UTF-8'
    );
    System.runAs(new User(Id = UserInfo.getUserId())) {
      insert seller;
      if (hasAccess) {
        insert new PermissionSetAssignment(
          AssigneeId = seller.Id,
          PermissionSetId = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = :ACCESS
          ]
          .Id
        );
      }
    }
    return seller;
  }
}
