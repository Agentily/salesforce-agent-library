/** Backs the prepare_save action. Words what would be saved. Saves nothing. */
public with sharing class SC_PrepareSave {
  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Proposal'
      description='What would be saved and who could see it, to confirm'
    )
    public String proposal = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the session can be saved'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the session cannot be saved'
    )
    public String errorMessage = '';
  }

  /**
   * Words sessions for confirmation.
   * @param requests the assessed calls
   * @return one result per request, in the same order
   */
  @InvocableMethod(
    label='SC Prepare Save'
    description='Describe the practice session that would be saved, without saving it'
  )
  public static List<Result> execute(List<SC_PracticeRecord> requests) {
    List<Result> results = new List<Result>();
    for (SC_PracticeRecord request : requests) {
      Result result = new Result();
      try {
        result.proposal = SC_SessionBuilder.build(request).proposal;
        result.isSuccess = true;
      } catch (SC_Playbook.PracticeException e) {
        result.errorMessage = e.getMessage();
      }
      results.add(result);
    }
    return results;
  }
}
