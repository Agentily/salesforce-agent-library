/**
 * Backs save_note. Target: "apex://SR_SaveNote"
 * Adds an internal comment to a case. It is never published to the customer
 * and never emailed. Call it only after the rep confirms the exact text.
 */
public with sharing class SR_SaveNote {
  @TestVisible
  private static final Integer MAX_BYTES = 4000;

  public class Request {
    @InvocableVariable(
      label='Case Reference'
      description='Case Id or case number'
      required=true
    )
    public String caseRef;
    @InvocableVariable(
      label='Note Type'
      description='"reply" for a draft reply; anything else is an internal note'
    )
    public String noteType;
    @InvocableVariable(
      label='Note Text'
      description='Exact text the rep confirmed'
      required=true
    )
    public String noteText;
  }
  public class Result {
    @InvocableVariable(
      label='Comment Id'
      description='Id of the new case comment'
    )
    public String commentId;
    @InvocableVariable(
      label='Is Success'
      description='Whether the comment was saved'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the comment was not saved'
    )
    public String errorMessage;
  }

  /**
   * Save a confirmed note or draft reply as an internal case comment.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Save Internal Case Note'
    description='Save a confirmed note or draft reply as an internal case comment'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      try {
        if (String.isBlank(r.noteText)) {
          throw new SR_CaseFinder.CaseException('There is no text to save.');
        }
        Boolean isReply =
          r.noteType != null && r.noteType.toLowerCase().contains('reply');
        String body =
          (isReply ? 'DRAFT REPLY - NOT SENT\n\n' : 'INTERNAL NOTE\n\n') +
          r.noteText.trim();
        if (Blob.valueOf(body).size() > MAX_BYTES) {
          throw new SR_CaseFinder.CaseException(
            'The text is too long for a case comment. Shorten it and try again.'
          );
        }
        CaseComment note = new CaseComment(
          ParentId = SR_CaseFinder.find(r.caseRef),
          CommentBody = body,
          IsPublished = false
        );
        // One insert per request: an agent sends one confirmed note at a time.
        Database.insert(note, AccessLevel.USER_MODE);
        res.commentId = note.Id;
        res.isSuccess = true;
      } catch (Exception e) {
        res.errorMessage = safeMessage(e);
      }
      out.add(res);
    }
    return out;
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    if (e instanceof SR_CaseFinder.CaseException) {
      return e.getMessage();
    }
    if (e instanceof DmlException && ((DmlException) e).getNumDml() > 0) {
      return ((DmlException) e).getDmlMessage(0);
    }
    return 'Something went wrong. You may not have access to this data.';
  }
}
