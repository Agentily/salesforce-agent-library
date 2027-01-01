/**
 * Backs Case_Resolution_Agent action get_case: target "apex://CR_CaseLookup".
 *
 * Customer-facing, so the rules are strict:
 *  - a Case is returned only if it belongs to the verified Contact;
 *  - only PUBLISHED comments are returned, never internal notes or activities;
 *  - "not found" and "not yours" give the same message, so case numbers
 *    cannot be probed.
 *
 * `without sharing` + SYSTEM_MODE: the agent user has no sharing access to
 * customer Cases. The ContactId filter below is the access control. Do not
 * remove it, and always bind contactId from the verified session variable.
 */
public without sharing class CR_CaseLookup {
  private static final String NOT_FOUND = 'No case with that number was found on your account.';

  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified Contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Case Number'
      description='Case Number given by the customer'
      required=true
    )
    public String caseNumber;
  }

  public class Result {
    @InvocableVariable(
      label='Case Details'
      description='Customer-safe case details'
    )
    public String caseDetails;
    @InvocableVariable(
      label='Is Success'
      description='Whether a case was found for this customer'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Customer-safe reason when no case is returned'
    )
    public String errorMessage;
  }

  /**
   * Return customer-safe details of a case owned by the verified contact.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Get My Case'
    description='Return customer-safe details of a case owned by the verified contact'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      out.add(lookup(req));
    }
    return out;
  }

  private static Result lookup(Request req) {
    Result res = new Result();
    res.isSuccess = false;
    res.errorMessage = NOT_FOUND;
    if (String.isBlank(req.contactId) || String.isBlank(req.caseNumber)) {
      return res;
    }
    try {
      Id verifiedContact = (Id) req.contactId;
      String ref = req.caseNumber.trim();
      List<Case> cases = [
        SELECT
          CaseNumber,
          Subject,
          Status,
          Priority,
          CreatedDate,
          (
            SELECT CommentBody, CreatedDate
            FROM CaseComments
            WHERE IsPublished = TRUE
            ORDER BY CreatedDate DESC
            LIMIT 10
          )
        FROM Case
        WHERE CaseNumber = :ref AND ContactId = :verifiedContact
        WITH SYSTEM_MODE
        LIMIT 1
      ];
      if (cases.isEmpty()) {
        return res;
      }
      Case c = cases[0];
      List<String> lines = new List<String>{
        'Case ' +
        c.CaseNumber +
        ': ' +
        c.Subject,
        'Status: ' +
        c.Status +
        ' | Priority: ' +
        c.Priority,
        'Opened: ' + c.CreatedDate.date().format(),
        'Updates (newest first):'
      };
      if (c.CaseComments.isEmpty()) {
        lines.add('- none yet');
      }
      for (CaseComment cc : c.CaseComments) {
        lines.add(
          '- ' + cc.CreatedDate.date().format() + ': ' + cc.CommentBody
        );
      }
      res.caseDetails = String.join(lines, '\n').abbreviate(4000);
      res.isSuccess = true;
      res.errorMessage = null;
    } catch (Exception e) {
      // Never surface internal errors to a customer.
      System.debug(LoggingLevel.ERROR, 'CR_CaseLookup: ' + e.getMessage());
    }
    return res;
  }
}
