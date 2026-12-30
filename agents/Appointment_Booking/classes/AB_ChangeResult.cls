/** Output shared by AB_CheckChange and AB_SaveChange. */
public class AB_ChangeResult {
  @InvocableVariable(
    label='Message'
    description='The appointment details, or the reason the change is not possible. Safe to show the customer.'
  )
  public String message = '';
  @InvocableVariable(
    label='Is Success'
    description='Whether the check passed or the change was saved'
  )
  public Boolean isSuccess = false;
}
