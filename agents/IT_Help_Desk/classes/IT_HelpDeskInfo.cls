/** Backs the get_help_desk_info action: today's date, the topics and the contacts. */
public with sharing class IT_HelpDeskInfo {
  /** Input of the action. */
  public class Request {
    // Agentforce does not accept an action without an input.
    @InvocableVariable(
      label='Separator'
      description='Text to put between topics. Defaults to a semicolon.'
    )
    public String separator;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Today'
      description='Today in the time zone of the running user'
    )
    public String today;
    @InvocableVariable(
      label='Topics'
      description='Approved answers as name: topic (symptoms), or a sentence saying there are none'
    )
    public String topics;
    @InvocableVariable(
      label='IT Contact'
      description='Configured IT contact, or a sentence saying there is none'
    )
    public String itContact;
    @InvocableVariable(
      label='Security Contact'
      description='Configured security contact, or a sentence saying there is none'
    )
    public String securityContact;
    @InvocableVariable(
      label='Is Success'
      description='Whether the information was read'
    )
    public Boolean isSuccess = true;
    @InvocableVariable(
      label='Error Message'
      description='Reason for the user when the information was not read'
    )
    public String errorMessage = '';
  }

  /**
   * Gets the information the agent needs before it helps.
   * @param requests one entry per request
   * @return one result per request, in the same order
   */
  @InvocableMethod(
    label='Get Help Desk Info'
    description='Get today, the topics with approved answers, and the IT and security contacts'
  )
  public static List<Result> execute(List<Request> requests) {
    List<String> topics = new List<String>();
    for (IT_Answer__mdt answer : IT_Config.getAnswers()) {
      topics.add(
        answer.DeveloperName +
          ': ' +
          answer.Topic__c +
          (String.isBlank(answer.Symptoms__c)
            ? ''
            : ' (' + answer.Symptoms__c + ')')
      );
    }
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      result.today = Datetime.now().format('EEEE yyyy-MM-dd');
      result.topics = topics.isEmpty()
        ? 'There are no approved answers.'
        : String.join(topics, request.separator ?? '; ');
      result.itContact = IT_Config.getItContact();
      result.securityContact = IT_Config.getSecurityContact();
      results.add(result);
    }
    return results;
  }
}
