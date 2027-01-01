/**
 * Backs Website_Lead_Concierge action get_answers: target "apex://WL_GetAnswers".
 * Returns the active approved answers. Samples are labelled, so nobody mistakes
 * them for real answers.
 */
public with sharing class WL_GetAnswers {
  private static final Integer MAX_ANSWERS = 60;
  private static final Integer MAX_CHARACTERS = 20000;
  private static final String SAMPLE_LABEL = '[SAMPLE] ';

  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Maximum Answers'
      description='How many answers to return, up to 60'
    )
    public String maxAnswers;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Answers'
      description='The approved questions and answers'
    )
    public String answers = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether there is at least one approved answer'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why there are no answers'
    )
    public String errorMessage = '';
  }

  @TestVisible
  private static List<WL_Answer__mdt> approvedAnswers {
    get {
      if (approvedAnswers == null) {
        approvedAnswers = WL_SystemAccess.getActiveAnswers(MAX_ANSWERS);
      }
      return approvedAnswers;
    }
    set;
  }

  /**
   * Gets the approved answers.
   * @param requests How many answers are wanted
   * @return The approved answers for each request
   */
  @InvocableMethod(
    label='Get Approved Answers'
    description='Get the approved answers about the products and the company'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      results.add(buildResult(toLimit(request.maxAnswers)));
    }
    return results;
  }

  private static Integer toLimit(String value) {
    String digits = WL_Rules.tidy(value);
    return Pattern.matches('\\d{1,2}', digits)
      ? Integer.valueOf(digits)
      : MAX_ANSWERS;
  }

  private static Result buildResult(Integer wanted) {
    Result result = new Result();
    List<String> lines = new List<String>();
    Integer characterCount = 0;
    for (WL_Answer__mdt approved : approvedAnswers) {
      if (
        String.isBlank(approved.Question__c) ||
        String.isBlank(approved.Answer__c)
      ) {
        continue;
      }
      String line =
        '- ' +
        approved.Question__c.trim() +
        '\n  ' +
        (approved.Is_Sample__c ? SAMPLE_LABEL : '') +
        approved.Answer__c.trim();
      characterCount += line.length();
      // Whole answers only: half an answer could say the opposite.
      if (lines.size() >= wanted || characterCount > MAX_CHARACTERS) {
        break;
      }
      lines.add(line);
    }
    result.answers = String.join(lines, '\n');
    result.isSuccess = !lines.isEmpty();
    if (!result.isSuccess) {
      result.errorMessage = 'There are no approved answers yet.';
    }
    return result;
  }
}
