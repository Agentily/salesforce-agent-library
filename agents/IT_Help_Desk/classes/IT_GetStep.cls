/**
 * Backs the get_step action. Returns ONE step of an approved answer, so the agent
 * cannot give several at once or make up another.
 */
public with sharing class IT_GetStep {
  private static final String FIRST_STEP = '1';

  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Answer Name'
      description='Name of the approved answer, from the list of topics'
      required=true
    )
    public String answerName;
    @InvocableVariable(
      label='Step Number'
      description='Which step to get. Blank means the first.'
    )
    public String stepNumber;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Step Text'
      description='The approved step, or a blank text if there is none left'
    )
    public String stepText = '';
    @InvocableVariable(
      label='Next Step Number'
      description='Number to use to get the step after this one'
    )
    public String nextStepNumber = FIRST_STEP;
    @InvocableVariable(
      label='Is Success'
      description='Whether a step was found'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Reason for the user when no step was found'
    )
    public String errorMessage = '';
  }

  /**
   * Gets one step for each request.
   * @param requests the answer and step wanted
   * @return one result per request, in the same order
   */
  @InvocableMethod(
    label='Get Troubleshooting Step'
    description='Get one step of an approved IT answer'
  )
  public static List<Result> execute(List<Request> requests) {
    Map<String, List<String>> stepsByName = new Map<String, List<String>>();
    for (IT_Answer__mdt answer : IT_Config.getAnswers()) {
      stepsByName.put(
        answer.DeveloperName.toLowerCase(),
        IT_Config.getSteps(answer)
      );
    }
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      results.add(
        getStep(
          stepsByName.get(normalize(request.answerName)),
          request.stepNumber
        )
      );
    }
    return results;
  }

  /** Topics are listed as name: topic, so accept the whole entry too. */
  private static String normalize(String answerName) {
    return answerName?.substringBefore(':')?.trim()?.toLowerCase();
  }

  private static Result getStep(List<String> steps, String stepNumber) {
    Result result = new Result();
    if (steps == null) {
      result.errorMessage = 'There is no approved answer for that problem.';
      return result;
    }
    String wanted = String.isBlank(stepNumber) ? FIRST_STEP : stepNumber.trim();
    Integer position = Pattern.matches('\\d{1,4}', wanted)
      ? Integer.valueOf(wanted)
      : 0;
    if (position < 1 || position > steps.size()) {
      result.errorMessage = 'There are no more approved steps for that problem.';
      return result;
    }
    result.stepText = steps[position - 1];
    result.nextStepNumber = String.valueOf(position + 1);
    result.isSuccess = true;
    return result;
  }
}
