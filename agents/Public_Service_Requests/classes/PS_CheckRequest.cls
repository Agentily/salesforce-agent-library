/**
 * Backs Public_Service_Requests action check_request: target "apex://PS_CheckRequest".
 * Checks what the resident gave for the chosen type and lists what is missing.
 * Saves nothing.
 */
public with sharing class PS_CheckRequest {
  @TestVisible
  private static final String READY = 'ready';
  @TestVisible
  private static final String MISSING = 'missing';
  @TestVisible
  private static final String REFUSED = 'refused';
  @TestVisible
  private static final String DUPLICATE_NOTE = 'A request like this, for the same type and place, is already reported and still open. You can still send yours.';

  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Request Type'
      description='Type of request, named as in the list'
    )
    public String typeName;
    @InvocableVariable(
      label='Location'
      description='Where the problem is. Blank if not given.'
    )
    public String location;
    @InvocableVariable(
      label='Problem'
      description='What is wrong. Blank if not given.'
    )
    public String problem;
    @InvocableVariable(
      label='Detail 1'
      description='Answer to detail1 of the type. Blank if not given.'
    )
    public String detail1;
    @InvocableVariable(
      label='Detail 2'
      description='Answer to detail2 of the type. Blank if not given.'
    )
    public String detail2;
    @InvocableVariable(
      label='Detail 3'
      description='Answer to detail3 of the type. Blank if not given.'
    )
    public String detail3;
    @InvocableVariable(
      label='Reporter Name'
      description='Optional name of the resident'
    )
    public String reporterName;
    @InvocableVariable(
      label='Reporter Email'
      description='Optional email address of the resident'
    )
    public String reporterEmail;
    @InvocableVariable(
      label='Reporter Phone'
      description='Optional phone number of the resident'
    )
    public String reporterPhone;
    @InvocableVariable(
      label='Mentions Person'
      description='Whether the report says or suggests who did it'
    )
    public Boolean mentionsPerson;
    @InvocableVariable(
      label='Earlier Draft'
      description='Draft of an interrupted report to check and show again. When it is given, the other inputs are ignored.'
    )
    public String earlierDraft;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Check Result'
      description='ready, missing or refused'
    )
    public String checkResult = REFUSED;
    @InvocableVariable(
      label='Summary'
      description='Everything given so far, one line each'
    )
    public String summary = '';
    @InvocableVariable(
      label='Missing Details'
      description='Questions that still need an answer. Blank when none do.'
    )
    public String missingDetails = '';
    @InvocableVariable(
      label='Duplicate Note'
      description='What to say about a likely duplicate. Blank when there is none.'
    )
    public String duplicateNote = '';
    @InvocableVariable(
      label='Draft'
      description='The checked request, for the script to save. Never show it.'
    )
    public String draft = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the request is complete and ready to confirm'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why something was refused. Safe to show the visitor.'
    )
    public String errorMessage = '';
  }

  /**
   * Checks requests without saving them.
   * @param requests Details as the residents gave them
   * @return For each, a summary to confirm, what is missing, or why it was refused
   */
  @InvocableMethod(
    label='Check Service Request'
    description='Check a service request and list missing details without saving anything'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    Map<Integer, String> matchKeys = new Map<Integer, String>();
    for (Request request : requests) {
      Result result = new Result();
      results.add(result);
      try {
        PS_ServiceRequest checked = toServiceRequest(request);
        checked.check();
        fill(result, checked);
        if (result.isSuccess) {
          matchKeys.put(results.size() - 1, checked.getMatchKey());
        }
      } catch (PS_Rules.VisitorException refusal) {
        result.errorMessage = refusal.getMessage();
      }
    }
    addDuplicateNotes(results, matchKeys);
    return results;
  }

  private static PS_ServiceRequest toServiceRequest(Request request) {
    if (request.mentionsPerson == true) {
      PS_Rules.refusePerson();
    }
    if (String.isNotBlank(request.earlierDraft)) {
      return PS_ServiceRequest.fromDraft(request.earlierDraft);
    }
    PS_ServiceRequest raw = new PS_ServiceRequest();
    raw.typeName = request.typeName;
    raw.location = request.location;
    raw.problem = request.problem;
    raw.details = new List<String>{
      request.detail1,
      request.detail2,
      request.detail3
    };
    raw.reporterName = request.reporterName;
    raw.reporterEmail = request.reporterEmail;
    raw.reporterPhone = request.reporterPhone;
    return raw;
  }

  private static void fill(Result result, PS_ServiceRequest checked) {
    List<String> questions = checked.getMissing();
    result.summary = checked.summarize();
    result.draft = checked.toDraft();
    result.isSuccess = questions.isEmpty();
    if (result.isSuccess) {
      result.checkResult = READY;
    } else {
      result.checkResult = MISSING;
      result.missingDetails = '- ' + String.join(questions, '\n- ');
    }
  }

  private static void addDuplicateNotes(
    List<Result> results,
    Map<Integer, String> matchKeys
  ) {
    if (matchKeys.isEmpty()) {
      return;
    }
    Map<String, Id> openMatches = PS_SystemAccess.getOpenMatches(
      new Set<String>(matchKeys.values())
    );
    for (Integer position : matchKeys.keySet()) {
      if (openMatches.containsKey(matchKeys.get(position))) {
        results[position].duplicateNote = DUPLICATE_NOTE;
      }
    }
  }
}
