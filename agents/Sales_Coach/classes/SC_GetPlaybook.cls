/** Backs the get_playbook action. Returns the company's criteria and approved facts. */
public with sharing class SC_GetPlaybook {
  private static final String FACTS = 'facts';

  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Content'
      description='What to get: all, or facts for the product facts only'
      required=true
    )
    public String content;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Criteria'
      description='Playbook criteria with their keys and what good looks like'
    )
    public String criteria = '';
    @InvocableVariable(
      label='Product Facts'
      description='The only approved product facts'
    )
    public String productFacts = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the playbook could be read'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the playbook could not be read'
    )
    public String errorMessage = '';
  }

  /**
   * Gets the playbook.
   * @param requests what to get
   * @return one result per request, in the same order
   */
  @InvocableMethod(
    label='SC Get Playbook'
    description='Get the playbook criteria and the approved product facts'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      try {
        if (!FACTS.equalsIgnoreCase(request.content?.trim())) {
          result.criteria = describeCriteria();
        }
        result.productFacts = describeFacts();
        result.isSuccess = true;
      } catch (SC_Playbook.PracticeException e) {
        result.errorMessage = e.getMessage();
      }
      results.add(result);
    }
    return results;
  }

  private static String describeCriteria() {
    List<String> lines = new List<String>();
    Boolean hasSample = false;
    for (SC_Criterion__mdt criterion : SC_Playbook.getCriteria()) {
      lines.add(
        '- ' +
          criterion.MasterLabel +
          ' [key: ' +
          criterion.DeveloperName +
          ']: ' +
          criterion.Good_Looks_Like__c
      );
      hasSample = hasSample || criterion.Sample__c;
    }
    return addNotice(lines, hasSample);
  }

  private static String describeFacts() {
    List<String> lines = new List<String>();
    Boolean hasSample = false;
    for (SC_Product_Fact__mdt fact : SC_Playbook.getFacts()) {
      lines.add('- ' + fact.MasterLabel + ': ' + fact.Fact__c);
      hasSample = hasSample || fact.Sample__c;
    }
    return lines.isEmpty()
      ? 'No approved product facts are set up.'
      : addNotice(lines, hasSample);
  }

  private static String addNotice(List<String> lines, Boolean hasSample) {
    if (hasSample) {
      lines.add('Note: ' + SC_Playbook.SAMPLE_NOTICE);
    }
    return String.join(lines, '\n');
  }
}
