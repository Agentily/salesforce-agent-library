/**
 * Backs the start_practice action. Opens a simulated call: gives the exact text
 * that says it is a simulation, and the buyer the agent plays. Saves nothing.
 */
public with sharing class SC_StartPractice {
  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Scenario Key'
      description='Key of the scenario the seller chose, from the list'
      required=true
    )
    public String scenarioKey;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Checked Key'
      description='Key of the scenario that was started'
    )
    public String checkedKey = '';
    @InvocableVariable(
      label='Practice Id'
      description='Identifies this practice call, so it is saved only once'
    )
    public String practiceId = '';
    @InvocableVariable(
      label='Introduction'
      description='Text to show before the call starts'
    )
    public String introduction = '';
    @InvocableVariable(
      label='Buyer Name'
      description='Name of the fictional buyer'
    )
    public String buyerName = '';
    @InvocableVariable(
      label='Buyer Profile'
      description='Who the fictional buyer is and how they behave'
    )
    public String buyerProfile = '';
    @InvocableVariable(
      label='Objections'
      description='Objections the buyer raises, one per line, in order'
    )
    public String objections = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the practice can start'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the practice cannot start'
    )
    public String errorMessage = '';
  }

  /**
   * Starts practice calls.
   * @param requests the scenarios chosen
   * @return one result per request, in the same order
   */
  @InvocableMethod(
    label='SC Start Practice'
    description='Start a simulated sales call for one scenario'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      try {
        results.add(start(SC_Playbook.getScenario(request.scenarioKey)));
      } catch (SC_Playbook.PracticeException e) {
        Result failure = new Result();
        failure.errorMessage = e.getMessage();
        results.add(failure);
      }
    }
    return results;
  }

  private static Result start(SC_Scenario__mdt scenario) {
    Result result = new Result();
    result.checkedKey = scenario.DeveloperName;
    result.practiceId = UUID.randomUUID().toString();
    result.buyerName = scenario.Buyer_Name__c;
    result.buyerProfile = scenario.Buyer_Profile__c ?? '';
    result.objections = String.join(
      SC_Playbook.splitLines(scenario.Objections__c),
      '\n'
    );
    result.introduction = String.join(
      new List<String>{
        'This is a practice call, a simulation. ' +
        scenario.Buyer_Name__c +
        ' is fictional and played by me, an AI.' +
        (scenario.Sample__c ? ' ' + SC_Playbook.SAMPLE_NOTICE : ''),
        'Scenario: ' +
        scenario.MasterLabel +
        '. ' +
        scenario.Summary__c,
        'Your goal: ' + scenario.Seller_Goal__c,
        'Say "stop" or "end practice" at any time to end the call and get feedback. It ends by itself after ' +
        SC_LogTurn.MAX_TURNS +
        ' messages from you. I keep your messages during this chat only to give feedback on them. Please use no real customer details.',
        'The call starts now.',
        scenario.Buyer_Name__c +
        ' (simulated buyer): ' +
        scenario.Opening_Line__c
      },
      '\n\n'
    );
    result.isSuccess = true;
    return result;
  }
}
