/**
 * Backs build_brief and get_email_facts. Target: "apex://PR_BuildBrief"
 * Writes a brief, reasons to reach out and email-safe facts for one record from
 * Salesforce data only. emailFacts never contains cases, deal names or amounts.
 */
public with sharing class PR_BuildBrief {
  private static final String NO_VALUE = 'none';

  /** The record to brief on. */
  public class Request {
    @InvocableVariable(
      label='Record Id'
      description='Account, contact or lead Id'
      required=true
    )
    public String recordId;
  }

  /** The brief, or why there is none. */
  public class Result {
    @InvocableVariable(
      label='Brief'
      description='Company, people, deals, activity, open cases and what is missing. For the seller only.'
    )
    public String brief = NO_VALUE;
    @InvocableVariable(
      label='Reasons'
      description='Reasons to reach out, each with the record fact behind it. For the seller only.'
    )
    public String reasons = NO_VALUE;
    @InvocableVariable(
      label='People'
      description='People at the account to choose from. "none" for a contact or lead'
    )
    public String people = NO_VALUE;
    @InvocableVariable(
      label='Email Facts'
      description='The only record facts an outreach email may use'
    )
    public String emailFacts = NO_VALUE;
    @InvocableVariable(
      label='Contact Notes'
      description='Contact preferences and missing email address, to tell the seller'
    )
    public String contactNotes = NO_VALUE;
    @InvocableVariable(
      label='Can Email'
      description='Whether an email may be drafted for this record'
    )
    public Boolean canEmail = false;
    @InvocableVariable(
      label='Email Block'
      description='Why no email may be drafted'
    )
    public String emailBlock = NO_VALUE;
    @InvocableVariable(
      label='Is Success'
      description='Whether the record was found and read'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the record could not be read'
    )
    public String errorMessage = NO_VALUE;
  }

  /**
   * Builds a brief for each record.
   * @param requests Records to brief on
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Build Prospect Brief'
    description='Build a research brief, reasons to reach out and email-safe facts for an account, contact or lead'
  )
  public static List<Result> execute(List<Request> requests) {
    Set<Id> recordIds = new Set<Id>();
    for (Request request : requests) {
      recordIds.add(PR_TextUtil.toRecordId(request.recordId));
    }
    recordIds.remove(null);
    PR_BriefSelector.BriefData data = PR_BriefSelector.getData(recordIds);
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Id recordId = PR_TextUtil.toRecordId(request.recordId);
      if (
        data.peopleById.containsKey(recordId) ||
        data.accountsById.containsKey(recordId)
      ) {
        results.add(buildResult(getScope(recordId, data)));
      } else {
        Result notFound = new Result();
        notFound.errorMessage = 'That account, contact or open lead was not found among the records you can see.';
        results.add(notFound);
      }
    }
    return results;
  }

  private static PR_BriefWriter.Scope getScope(
    Id recordId,
    PR_BriefSelector.BriefData data
  ) {
    PR_BriefWriter.Scope scope = new PR_BriefWriter.Scope();
    scope.person = data.peopleById.get(recordId);
    Id accountId = scope.person == null ? recordId : scope.person.accountId;
    Id ownerId = accountId ?? recordId;
    scope.leadRecord = data.leadsById.get(recordId);
    scope.profile = data.profilesById.get(accountId);
    scope.companyName = scope.person == null
      ? PR_TextUtil.toLine(data.accountsById.get(accountId).Name)
      : scope.person.company;
    scope.team = data.peopleByAccountId.get(accountId) ??
      new List<PR_PersonSelector.Person>();
    scope.deals = data.opportunitiesByAccountId.get(accountId) ??
      new List<Opportunity>();
    scope.activities = data.activitiesByOwnerId.get(ownerId) ??
      new List<PR_BriefSelector.ActivityItem>();
    scope.openCases = data.casesByOwnerId.get(ownerId) ?? new List<Case>();
    scope.unreadableParts = data.unreadableParts;
    scope.reasons = PR_OutreachReasons.getReasons(
      scope.deals,
      scope.activities,
      !scope.unreadableParts.contains('tasks') &&
      !scope.unreadableParts.contains('events'),
      scope.person,
      scope.leadRecord
    );
    return scope;
  }

  private static Result buildResult(PR_BriefWriter.Scope scope) {
    Result result = new Result();
    result.isSuccess = true;
    result.brief = PR_BriefWriter.write(scope);
    result.reasons = describeReasons(scope);
    if (scope.person == null) {
      result.people = describeChoices(scope);
      result.emailBlock = 'An email needs a person. Ask which contact it is for.';
    } else {
      String emailBlock = PR_OutreachRules.getEmailBlock(scope.person);
      result.canEmail = emailBlock == '';
      result.emailBlock = emailBlock == '' ? NO_VALUE : emailBlock;
      result.emailFacts = describeEmailFacts(scope);
      result.contactNotes = describeContactNotes(scope.person);
    }
    return result;
  }

  private static String describeReasons(PR_BriefWriter.Scope scope) {
    List<String> lines = new List<String>();
    for (Integer i = 0; i < scope.reasons.size(); i++) {
      lines.add((i + 1) + '. ' + scope.reasons[i].forSeller);
    }
    if (lines.isEmpty()) {
      lines.add('No record fact supports a reason to reach out right now.');
    }
    if (!scope.openCases.isEmpty()) {
      lines.add(
        'Caution: there are open support cases. Check with the support team first, and leave cases out of the email.'
      );
    }
    for (PR_BriefSelector.ActivityItem item : scope.activities) {
      if (!item.isDone) {
        lines.add(
          'Caution: activity is already planned or open. Check it first, so the company is not contacted twice.'
        );
        break;
      }
    }
    return String.join(lines, '\n');
  }

  private static String describeChoices(PR_BriefWriter.Scope scope) {
    if (scope.team.isEmpty()) {
      return 'No contacts on this account are visible to you.';
    }
    List<String> lines = new List<String>();
    for (
      Integer i = 0; i < scope.team.size() && i < PR_BriefWriter.MAX_PEOPLE; i++
    ) {
      lines.add(
        (i + 1) +
          '. ' +
          scope.team[i].describe() +
          ' ' +
          scope.team[i].describePreferences()
      );
    }
    PR_BriefWriter.addMore(lines, scope.team.size(), PR_BriefWriter.MAX_PEOPLE);
    return String.join(lines, '\n');
  }

  private static String describeEmailFacts(PR_BriefWriter.Scope scope) {
    PR_PersonSelector.Person person = scope.person;
    List<String> lines = new List<String>{
      'Recipient: ' + (person.firstName == '' ? person.name : person.firstName)
    };
    if (person.title != '') {
      lines.add('Recipient job title: ' + person.title);
    }
    if (person.company != '') {
      lines.add('Recipient company: ' + person.company);
    }
    if (person.industry != '') {
      lines.add('Industry: ' + person.industry);
    }
    lines.add('Sender: ' + UserInfo.getName());
    if (person.isDoNotCall != false) {
      lines.add('Do not suggest or mention a phone call.');
    }
    lines.add('Reasons to reach out:');
    if (scope.reasons.isEmpty()) {
      lines.add('None on record. Write a plain introduction.');
    }
    for (Integer i = 0; i < scope.reasons.size(); i++) {
      lines.add((i + 1) + '. ' + scope.reasons[i].forEmail);
    }
    return String.join(lines, '\n');
  }

  private static String describeContactNotes(PR_PersonSelector.Person person) {
    List<String> notes = new List<String>();
    String preferences = person.describePreferences();
    if (preferences != '') {
      notes.add(preferences);
    }
    if (String.isBlank(person.email)) {
      notes.add('No email address is visible on the record.');
    }
    return notes.isEmpty() ? NO_VALUE : String.join(notes, ' ');
  }
}
