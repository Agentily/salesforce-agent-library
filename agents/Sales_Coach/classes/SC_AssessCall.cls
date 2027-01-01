/**
 * Backs the assess_call action. Checks the model's ratings of a practice call
 * and writes the feedback text. Saves nothing.
 */
public with sharing class SC_AssessCall {
  private static final String FIRST_TRY = '0';

  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Transcript'
      description='The log of the practice call'
      required=true
    )
    public String transcript;
    @InvocableVariable(
      label='Ratings'
      description='JSON list with criterion, level and quote for each criterion'
      required=true
    )
    public String ratings;
    @InvocableVariable(
      label='Strength'
      description='What went well, in one sentence, or none'
    )
    public String strength;
    @InvocableVariable(
      label='Next Step'
      description='What to try next time, in one sentence'
    )
    public String nextStep;
    @InvocableVariable(
      label='Lines To Check'
      description='JSON list of quotes with unapproved claims or pressure, or none'
    )
    public String linesToCheck;
    @InvocableVariable(
      label='Earlier Tries'
      description='How many times this call was rated before, as a whole number'
    )
    public String earlierTries;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Feedback Text'
      description='The complete feedback to show'
    )
    public String feedbackText = '';
    @InvocableVariable(
      label='Checked Ratings'
      description='Ratings after the check'
    )
    public String checkedRatings = '';
    @InvocableVariable(
      label='Checked Strength'
      description='What went well, as shown'
    )
    public String checkedStrength = 'none';
    @InvocableVariable(
      label='Checked Next Step'
      description='What to try next time, as shown'
    )
    public String checkedNextStep = 'none';
    @InvocableVariable(
      label='Tries Made'
      description='How many times this call was rated, as a whole number'
    )
    public String triesMade = '1';
    @InvocableVariable(
      label='Is Success'
      description='Whether the ratings passed the check'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='What is wrong with the ratings'
    )
    public String errorMessage = '';
  }

  /**
   * Checks ratings and writes feedback.
   * @param requests the calls and their ratings
   * @return one result per request, in the same order
   */
  @InvocableMethod(
    label='SC Assess Call'
    description='Check the ratings of a practice call and write the feedback'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Boolean isFirstTry =
        String.isBlank(request.earlierTries) ||
        request.earlierTries.trim() == FIRST_TRY;
      Result result = new Result();
      result.triesMade = isFirstTry ? '1' : '2';
      try {
        assess(request, isFirstTry, result);
      } catch (SC_Playbook.PracticeException e) {
        result.errorMessage = e.getMessage();
      }
      results.add(result);
    }
    return results;
  }

  private static void assess(
    Request request,
    Boolean isFirstTry,
    Result result
  ) {
    SC_Assessment.Outcome outcome = SC_Assessment.evaluate(
      request.transcript,
      request.ratings,
      request.strength,
      request.nextStep,
      request.linesToCheck
    );
    // A wrong quote gets one more try, so that a slip does not cost the seller.
    if (isFirstTry && !outcome.unmatched.isEmpty()) {
      throw new SC_Playbook.PracticeException(
        'These quotes are not the seller\'s exact words: ' +
          String.join(outcome.unmatched, ', ') +
          '. Copy one unbroken part of a single Seller message, or use Not shown.'
      );
    }
    result.feedbackText = describe(outcome);
    result.checkedRatings = JSON.serialize(outcome.ratings);
    result.checkedStrength = outcome.strength;
    result.checkedNextStep = outcome.nextStep;
    result.isSuccess = true;
  }

  private static String describe(SC_Assessment.Outcome outcome) {
    List<String> lines = new List<String>{
      'This is practice feedback from an AI, not a performance review. It can be wrong.',
      outcome.describeTotals()
    };
    List<SC_Criterion__mdt> criteria = SC_Playbook.getCriteria();
    for (Integer i = 0; i < criteria.size(); i++) {
      SC_Assessment.Rating rating = outcome.ratings[i];
      String line = '- ' + criteria[i].MasterLabel + ': ' + rating.level + '.';
      if (rating.level != SC_Assessment.NOT_SHOWN) {
        line += ' You said: "' + rating.quote + '"';
      }
      if (rating.level != SC_Assessment.SHOWN) {
        line += ' What good looks like: ' + criteria[i].Good_Looks_Like__c;
      }
      lines.add(line);
    }
    if (outcome.strength != 'none') {
      lines.add('Went well: ' + outcome.strength);
    }
    if (outcome.nextStep != 'none') {
      lines.add('Try next time: ' + outcome.nextStep);
    }
    if (!outcome.linesToCheck.isEmpty()) {
      lines.add(
        'Check before you say this to a customer, because it is not an approved product fact or may put pressure on them: "' +
          String.join(outcome.linesToCheck, '"; "') +
          '"'
      );
    }
    return String.join(lines, '\n');
  }
}
