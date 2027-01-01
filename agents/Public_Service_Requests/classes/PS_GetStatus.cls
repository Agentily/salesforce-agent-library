/**
 * Backs Public_Service_Requests action get_status: target "apex://PS_GetStatus".
 * Gives a status only for the right reference and the right tracking code. Every
 * failure gets the same reply, so nobody can find out which references exist.
 */
public with sharing class PS_GetStatus {
  @TestVisible
  private static final String NOT_FOUND = 'No request matches that reference and tracking code. Please check both. After several wrong tries, checks are paused for a while.';
  private static final String FOUND_RESULT = 'found';
  private static final String NOT_FOUND_RESULT = 'not_found';
  private static final Integer REFERENCE_LENGTH = 8;
  private static final Integer MAX_UPDATE = 1000;
  private static final String DATE_FORMAT = 'd MMMM yyyy';

  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Reference'
      description='Reference the visitor gave'
    )
    public String reference;
    @InvocableVariable(
      label='Tracking Code'
      description='Tracking code the visitor gave'
    )
    public String trackingCode;
    @InvocableVariable(
      label='Session Id'
      description='Messaging Session Id from the platform, never from the visitor'
    )
    public String sessionId;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(label='Lookup Result' description='found or not_found')
    public String lookupResult = NOT_FOUND_RESULT;
    @InvocableVariable(
      label='Status Text'
      description='Type, status, dates and public update. Blank when not found.'
    )
    public String statusText = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the reference and the code were right'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='The same text for every failure. Safe to show the visitor.'
    )
    public String errorMessage = NOT_FOUND;
  }

  /**
   * Gets the status of requests.
   * @param requests References with tracking codes
   * @return The public status of each, or the same refusal
   */
  @InvocableMethod(
    label='Get Service Request Status'
    description='Get the public status of a request from its reference and tracking code'
  )
  public static List<Result> execute(List<Request> requests) {
    try {
      return checkAll(requests);
    } catch (Exception problem) {
      // Without a saved count there is no limit, so nothing is shown.
      PS_Rules.logProblem('PS_GetStatus', problem);
      List<Result> refusals = new List<Result>();
      for (Integer i = 0; i < requests.size(); i++) {
        refusals.add(new Result());
      }
      return refusals;
    }
  }

  private static List<Result> checkAll(List<Request> requests) {
    Set<String> references = new Set<String>();
    for (Request request : requests) {
      references.addAll(getReferenceForms(request.reference));
    }
    Map<String, Case> casesByReference = references.isEmpty()
      ? new Map<String, Case>()
      : PS_SystemAccess.getCasesByReference(references);
    Set<String> guardKeys = new Set<String>();
    for (Case found : casesByReference.values()) {
      guardKeys.add(found.Id);
    }
    for (Request request : requests) {
      guardKeys.add(PS_Rules.toSessionKey(request.sessionId));
    }
    guardKeys.remove(null);
    PS_FailedChecks failedChecks = new PS_FailedChecks(guardKeys);
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      results.add(
        checkOne(
          request,
          findCase(request.reference, casesByReference),
          failedChecks
        )
      );
    }
    failedChecks.save();
    return results;
  }

  private static Result checkOne(
    Request request,
    Case found,
    PS_FailedChecks failedChecks
  ) {
    Result result = new Result();
    List<String> guardKeys = new List<String>();
    if (found != null) {
      guardKeys.add(found.Id);
    }
    String sessionKey = PS_Rules.toSessionKey(request.sessionId);
    if (sessionKey != null) {
      guardKeys.add(sessionKey);
    }
    if (failedChecks.isPaused(guardKeys)) {
      return result;
    }
    if (
      !PS_TrackingCode.matches(request.trackingCode, found?.PS_Tracking_Hash__c)
    ) {
      failedChecks.addFailure(guardKeys);
      return result;
    }
    // The session count stays: a right code must not buy more guesses at others.
    failedChecks.clear(found.Id);
    result.lookupResult = FOUND_RESULT;
    result.statusText = describe(found);
    result.isSuccess = true;
    result.errorMessage = '';
    return result;
  }

  private static Case findCase(
    String reference,
    Map<String, Case> casesByReference
  ) {
    for (String form : getReferenceForms(reference)) {
      if (casesByReference.containsKey(form)) {
        return casesByReference.get(form);
      }
    }
    return null;
  }

  /** The reference as typed, and with the leading zeros people leave out. */
  private static List<String> getReferenceForms(String reference) {
    String tidied = PS_Rules.tidy(reference).removeStart('#').toUpperCase();
    if (!Pattern.matches('[A-Z0-9-]{1,30}', tidied)) {
      return new List<String>();
    }
    return new List<String>{ tidied, tidied.leftPad(REFERENCE_LENGTH, '0') };
  }

  private static String describe(Case found) {
    List<String> lines = new List<String>{
      'Type: ' + (found.PS_Request_Type__c ?? 'Service request'),
      'Status: ' + getPublicStatus(found),
      'Reported: ' + found.CreatedDate.format(DATE_FORMAT)
    };
    if (found.IsClosed && found.ClosedDate != null) {
      lines.add('Closed: ' + found.ClosedDate.format(DATE_FORMAT));
    }
    String publicUpdate = PS_Rules.tidy(found.PS_Public_Update__c);
    lines.add(
      publicUpdate == ''
        ? 'Update from the team: none yet'
        : 'Update from the team: "' + publicUpdate.left(MAX_UPDATE) + '"'
    );
    return String.join(lines, '\n');
  }

  /** Internal status names, such as Escalated, are never shown. */
  private static String getPublicStatus(Case found) {
    if (found.IsClosed) {
      return 'Closed';
    }
    return found.Status == defaultStatus ? 'Received' : 'In progress';
  }

  private static String defaultStatus {
    get {
      if (defaultStatus == null) {
        defaultStatus = PS_SystemAccess.getDefaultStatus();
      }
      return defaultStatus;
    }
    set;
  }
}
