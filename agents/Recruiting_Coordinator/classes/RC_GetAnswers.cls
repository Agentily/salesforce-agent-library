/**
 * Backs Recruiting_Coordinator action get_answers: target "apex://RC_GetAnswers".
 * Returns the active approved answers with their keys. Samples are labelled.
 */
public with sharing class RC_GetAnswers {
  private static final Integer MAX_ANSWERS = 60;
  private static final Integer MAX_CHARACTERS = 20000;

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Maximum Answers'
      description='How many answers to return, up to 60'
    )
    public String maxAnswers;
  }

  /** The answer to one request. */
  public class Result {
    @InvocableVariable(
      label='Answers'
      description='Key, question and approved answer'
    )
    public String answers = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the answers were read'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why there are no answers'
    )
    public String errorMessage = '';
  }

  /**
   * Gets approved answers.
   * @param requests How many answers are wanted
   * @return One result for each request
   */
  @InvocableMethod(
    label='RC Get Approved Answers'
    description='Get the approved answers to questions from candidates (read-only)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<String> lines = new List<String>();
    Integer characterCount = 0;
    for (RC_Answer__mdt approved : RC_ReplyWriter.getAnswers().values()) {
      String line =
        '- [' +
        approved.DeveloperName +
        '] ' +
        approved.Question__c.trim() +
        '\n  ' +
        (approved.Is_Sample__c ? '(SAMPLE) ' : '') +
        approved.Answer__c.trim();
      characterCount += line.length();
      // Whole answers only: half an answer could say the opposite.
      if (characterCount > MAX_CHARACTERS) {
        break;
      }
      lines.add(line);
    }
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      results.add(toResult(lines, request.maxAnswers));
    }
    return results;
  }

  private static Result toResult(List<String> lines, String maxAnswers) {
    String digits = RC_Rules.tidy(maxAnswers);
    Integer wanted = Pattern.matches('\\d{1,2}', digits)
      ? Integer.valueOf(digits)
      : MAX_ANSWERS;
    List<String> chosen = new List<String>();
    for (
      Integer i = 0;
      i < Math.min(Math.min(wanted, MAX_ANSWERS), lines.size());
      i++
    ) {
      chosen.add(lines[i]);
    }
    Result result = new Result();
    // Without answers the facts of an opening can still be used, so this is not a failure.
    result.answers = chosen.isEmpty()
      ? 'There are no approved answers yet.'
      : String.join(chosen, '\n');
    result.isSuccess = true;
    return result;
  }
}
