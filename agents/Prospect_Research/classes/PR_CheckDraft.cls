/**
 * Backs check_draft. Target: "apex://PR_CheckDraft"
 * Checks a written draft before the seller sees it. It saves nothing.
 */
public with sharing class PR_CheckDraft {
  private static final String NO_VALUE = 'none';

  /** A written draft. */
  public class Request {
    @InvocableVariable(
      label='Record Id'
      description='Contact or lead the draft is for'
      required=true
    )
    public String recordId;
    @InvocableVariable(
      label='Draft Text'
      description='Written draft that starts with a "Subject:" line'
      required=true
    )
    public String draftText;
  }

  /** The checked draft, or why it was refused. */
  public class Result {
    @InvocableVariable(
      label='Email Subject'
      description='Subject of the checked draft'
    )
    public String emailSubject = NO_VALUE;
    @InvocableVariable(
      label='Email Body'
      description='Text of the checked draft'
    )
    public String emailBody = NO_VALUE;
    @InvocableVariable(
      label='Is Success'
      description='Whether the draft may be shown and saved'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the draft was refused'
    )
    public String errorMessage = NO_VALUE;
  }

  /**
   * Checks each draft.
   * @param requests Drafts to check
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Check Outreach Draft'
    description='Check an outreach draft against contact preferences and content rules without saving it'
  )
  public static List<Result> execute(List<Request> requests) {
    Set<Id> personIds = new Set<Id>();
    for (Request request : requests) {
      personIds.add(PR_TextUtil.toRecordId(request.recordId));
    }
    Map<Id, PR_PersonSelector.Person> peopleById;
    try {
      peopleById = PR_PersonSelector.getPeopleById(personIds);
    } catch (QueryException noAccess) {
      // Everyone is then reported as not found, and every draft is refused.
      peopleById = new Map<Id, PR_PersonSelector.Person>();
    }
    PR_OutreachRules.InternalRecords internalRecords = PR_OutreachRules.getInternalRecords(
      peopleById.values()
    );
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      try {
        PR_OutreachRules.Draft draft = PR_OutreachRules.parse(
          request.draftText
        );
        PR_OutreachRules.validate(
          peopleById.get(PR_TextUtil.toRecordId(request.recordId)),
          draft,
          internalRecords
        );
        result.emailSubject = draft.subject;
        result.emailBody = draft.body;
        result.isSuccess = true;
      } catch (PR_OutreachRules.OutreachException refusal) {
        result.errorMessage = refusal.getMessage();
      }
      results.add(result);
    }
    return results;
  }
}
