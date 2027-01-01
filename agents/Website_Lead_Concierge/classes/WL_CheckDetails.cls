/**
 * Backs Website_Lead_Concierge action check_details: target "apex://WL_CheckDetails".
 * Checks the format only and saves nothing. It never looks up the email address,
 * so its answer cannot show whether the address is already known.
 */
public with sharing class WL_CheckDetails {
  /** Input of the action. */
  public class Request {
    @InvocableVariable(label='Name' description='Name the visitor gave')
    public String fullName;
    @InvocableVariable(label='Company' description='Company the visitor gave')
    public String company;
    @InvocableVariable(
      label='Email'
      description='Email address the visitor gave'
    )
    public String email;
    @InvocableVariable(
      label='Need'
      description='What the visitor said they need. Blank if they did not say.'
    )
    public String need;
    @InvocableVariable(
      label='Company Size'
      description='Company size the visitor gave. Blank if they did not say.'
    )
    public String companySize;
    @InvocableVariable(
      label='Timing'
      description='Timing the visitor gave. Blank if they did not say.'
    )
    public String timing;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(label='Checked Name' description='Tidied name')
    public String checkedName = '';
    @InvocableVariable(label='Checked Company' description='Tidied company')
    public String checkedCompany = '';
    @InvocableVariable(label='Checked Email' description='Tidied email address')
    public String checkedEmail = '';
    @InvocableVariable(label='Checked Need' description='Tidied need')
    public String checkedNeed = '';
    @InvocableVariable(label='Checked Size' description='Tidied company size')
    public String checkedSize = '';
    @InvocableVariable(label='Checked Timing' description='Tidied timing')
    public String checkedTiming = '';
    @InvocableVariable(
      label='Summary'
      description='The details for the visitor to confirm. Blank if the check failed.'
    )
    public String summary = '';
    @InvocableVariable(
      label='Consent Text'
      description='Consent wording to show word for word'
    )
    public String consentText = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the details passed the checks'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the details failed the checks. Safe to show the visitor.'
    )
    public String errorMessage = '';
  }

  /**
   * Checks details without saving them.
   * @param requests Details as the visitors gave them
   * @return Tidied details with a summary, or why they cannot be accepted
   */
  @InvocableMethod(
    label='Check Contact Details'
    description='Check a visitor\'s contact details without saving anything'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      results.add(result);
      try {
        fill(result, WL_Rules.check(toDetails(request)));
      } catch (WL_Rules.VisitorException refusal) {
        result.errorMessage = refusal.getMessage();
      } catch (WL_Rules.SetupException setupProblem) {
        WL_Rules.logProblem('WL_CheckDetails', setupProblem);
        result.errorMessage = 'Contact details cannot be taken right now.';
      }
    }
    return results;
  }

  private static WL_Rules.Details toDetails(Request request) {
    WL_Rules.Details details = new WL_Rules.Details();
    details.fullName = request.fullName;
    details.company = request.company;
    details.email = request.email;
    details.need = request.need;
    details.companySize = request.companySize;
    details.timing = request.timing;
    return details;
  }

  private static void fill(Result result, WL_Rules.Details details) {
    result.consentText = WL_Rules.getConsentText();
    result.checkedName = details.fullName;
    result.checkedCompany = details.company;
    result.checkedEmail = details.email;
    result.checkedNeed = details.need;
    result.checkedSize = details.companySize;
    result.checkedTiming = details.timing;
    result.summary = details.summarize();
    result.isSuccess = true;
  }
}
