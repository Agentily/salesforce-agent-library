/**
 * Backs Public_Service_Requests action open_request: target "apex://PS_OpenRequest".
 * Checks everything again and opens a case, with a reference and a tracking code.
 */
public with sharing class PS_OpenRequest {
  @TestVisible
  private static final String CLOSED = 'Requests cannot be opened in this chat right now. Nothing was saved.';
  @TestVisible
  private static final String FAILED = 'Your request could not be saved. Please try again later.';
  @TestVisible
  private static final String ALREADY_SAVED = 'This request was already saved. It was not saved a second time.';
  private static final String INCOMPLETE = 'Some details are missing. Nothing was saved.';
  private static final String UNVERIFIED = 'Reported in the public chat. The resident was not verified.';
  private static final Integer MAX_SUBJECT = 255;

  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Draft'
      description='The checked request the resident agreed to, kept by the script'
    )
    public String draft;
    @InvocableVariable(
      label='Session Id'
      description='Messaging Session Id from the platform, never from the visitor'
    )
    public String sessionId;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What happened, with the reference and tracking code. Blank if nothing was saved.'
    )
    public String message = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the request was saved'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why nothing was saved. Safe to show the visitor.'
    )
    public String errorMessage = '';
  }

  /** One accepted request on its way to being saved. */
  private class Candidate {
    private PS_ServiceRequest serviceRequest;
    private String sessionKey;
    private String trackingCode;
    private Case newCase;
    private Result result;
  }

  /**
   * Opens a case for each request.
   * @param requests Drafts the residents agreed to
   * @return Whether each was saved, with its reference and tracking code
   */
  @InvocableMethod(
    label='Open Service Request'
    description='Open a case from the details the resident agreed to'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<Candidate> candidates = new List<Candidate>();
    for (Request request : requests) {
      Result result = new Result();
      results.add(result);
      try {
        candidates.add(toCandidate(request, result));
      } catch (PS_Rules.VisitorException refusal) {
        result.errorMessage = refusal.getMessage();
      }
    }
    if (candidates.isEmpty()) {
      return results;
    }
    Savepoint beforeSave = Database.setSavepoint();
    try {
      // Locked, so the limits hold when two residents save at the same moment.
      PS_SystemAccess.lock('submissions');
      saveCases(refuseRepeats(candidates));
    } catch (Exception problem) {
      Database.rollback(beforeSave);
      PS_Rules.logProblem('PS_OpenRequest', problem);
      for (Candidate unsaved : candidates) {
        unsaved.result.isSuccess = false;
        unsaved.result.message = '';
        unsaved.result.errorMessage = FAILED;
      }
    }
    return results;
  }

  private static Candidate toCandidate(Request request, Result result) {
    Candidate accepted = new Candidate();
    accepted.serviceRequest = PS_ServiceRequest.fromDraft(request.draft);
    accepted.serviceRequest.check();
    if (!accepted.serviceRequest.getMissing().isEmpty()) {
      throw new PS_Rules.VisitorException(INCOMPLETE);
    }
    accepted.sessionKey = PS_Rules.toSessionKey(request.sessionId);
    accepted.result = result;
    return accepted;
  }

  /** Applies one save per agreement, the conversation limit and the daily limit. */
  private static List<Candidate> refuseRepeats(List<Candidate> candidates) {
    Set<String> submissionKeys = new Set<String>();
    Set<String> sessionKeys = new Set<String>();
    for (Candidate current : candidates) {
      submissionKeys.add(current.serviceRequest.submissionKey);
      sessionKeys.add(current.sessionKey);
    }
    Set<String> savedKeys = PS_SystemAccess.getSavedSubmissions(submissionKeys);
    Map<String, Integer> savedBySession = PS_SystemAccess.countRequestsBySession(
      sessionKeys
    );
    Integer requestsLeft = PS_Rules.getRequestsLeft();
    List<Candidate> toSave = new List<Candidate>();
    for (Candidate current : candidates) {
      Integer savedCount = savedBySession.get(current.sessionKey) ?? 0;
      if (savedKeys.contains(current.serviceRequest.submissionKey)) {
        current.result.message = ALREADY_SAVED;
        current.result.isSuccess = true;
      } else if (
        requestsLeft <= 0 ||
        (current.sessionKey != null &&
        savedCount >= PS_Rules.getConversationLimit())
      ) {
        current.result.errorMessage = CLOSED;
      } else {
        requestsLeft--;
        savedKeys.add(current.serviceRequest.submissionKey);
        savedBySession.put(current.sessionKey, savedCount + 1);
        toSave.add(current);
      }
    }
    return toSave;
  }

  private static void saveCases(List<Candidate> candidates) {
    if (candidates.isEmpty()) {
      return;
    }
    Set<String> matchKeys = new Set<String>();
    for (Candidate current : candidates) {
      matchKeys.add(current.serviceRequest.getMatchKey());
    }
    Map<String, Id> openMatches = PS_SystemAccess.getOpenMatches(matchKeys);
    Id ownerId = getCaseOwnerId();
    List<Case> cases = new List<Case>();
    for (Candidate current : candidates) {
      current.trackingCode = PS_TrackingCode.generate();
      current.newCase = buildCase(current, openMatches, ownerId);
      cases.add(current.newCase);
    }
    PS_SystemAccess.insertCases(cases, ownerId == null);
    Map<Id, String> references = PS_SystemAccess.getReferences(cases);
    for (Candidate current : candidates) {
      current.result.message = describeSaved(
        current,
        references.get(current.newCase.Id)
      );
      current.result.isSuccess = true;
    }
  }

  private static Case buildCase(
    Candidate current,
    Map<String, Id> openMatches,
    Id ownerId
  ) {
    PS_ServiceRequest details = current.serviceRequest;
    String matchKey = details.getMatchKey();
    Case newCase = new Case(
      Subject = (details.typeName +
        (details.location == '' ? '' : ': ' + details.location))
        .left(MAX_SUBJECT),
      Description = details.describeProblem() + '\n\n' + UNVERIFIED,
      Origin = PS_Rules.setting.Case_Origin__c,
      SuppliedName = toNull(details.reporterName),
      SuppliedEmail = toNull(details.reporterEmail),
      SuppliedPhone = toNull(details.reporterPhone),
      PS_Request_Type__c = details.typeName,
      PS_Location__c = toNull(details.location),
      PS_Match_Key__c = matchKey,
      PS_Duplicate_Of__c = openMatches.get(matchKey),
      PS_Submission_Key__c = details.submissionKey,
      PS_Session_Key__c = current.sessionKey,
      PS_Tracking_Hash__c = PS_TrackingCode.toStoredHash(current.trackingCode)
    );
    if (ownerId != null) {
      newCase.OwnerId = ownerId;
    }
    return newCase;
  }

  private static String describeSaved(Candidate current, String reference) {
    return 'Your request was saved.\nReference: ' +
      reference +
      '\nTracking code: ' +
      current.trackingCode +
      '\nKeep both safe and private: you need them to check the status. The tracking code is shown only once and cannot be recovered.\n' +
      current.serviceRequest.describeTarget();
  }

  private static String toNull(String value) {
    return String.isBlank(value) ? null : value;
  }

  /** The configured user or queue. Null means the active assignment rule decides. */
  private static Id getCaseOwnerId() {
    String ownerName = PS_Rules.tidy(PS_Rules.setting.Case_Owner__c);
    if (ownerName == '') {
      return null;
    }
    Id ownerId = PS_SystemAccess.getOwnerId(ownerName);
    if (ownerId == null) {
      System.debug(LoggingLevel.ERROR, 'PS_OpenRequest: Case Owner not found.');
    }
    return ownerId;
  }
}
