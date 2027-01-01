/**
 * Backs Proactive_Service_Outreach action explain_issue: target "apex://PO_ExplainIssue".
 * Gives the details of one service issue. Read-only.
 */
public with sharing class PO_ExplainIssue {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Service Issue'
      description='Title of the service issue, part of it, or its record Id'
      required=true
    )
    public String issueRef;
  }

  /** The details, or why there are none. */
  public class Result {
    @InvocableVariable(
      label='Issue Detail'
      description='Everything known about the issue'
    )
    public String issueDetail = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, in plain words'
    )
    public String errorMessage = '';
  }

  /**
   * Get the details of one service issue, with internal and customer wording kept apart.
   * @param requests The requests
   * @return One result for each request
   */
  @InvocableMethod(
    label='PO Explain Issue'
    description='Get the details of one service issue, with internal and customer wording kept apart'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<String> references = new List<String>();
    for (Request request : requests) {
      results.add(new Result());
      references.add(request.issueRef);
    }
    try {
      List<PO_IssueFinder.Match> matches = PO_IssueFinder.find(references);
      for (Integer i = 0; i < results.size(); i++) {
        results[i].isSuccess = matches[i].record != null;
        results[i].errorMessage = matches[i].errorMessage;
        results[i].issueDetail = matches[i].record == null
          ? ''
          : describe(matches[i].record);
      }
    } catch (QueryException noAccess) {
      for (Result result : results) {
        result.errorMessage = PO_Text.UNAVAILABLE;
      }
    }
    return results;
  }

  private static String describe(PO_Service_Issue__c issue) {
    String rules = PO_CustomerFinder.describeRules(issue);
    return String.join(
      new List<String>{
        'Title (internal): ' + issue.Name,
        'Status: ' + issue.Status__c,
        'Product: ' + (issue.Product__r?.Name ?? 'none'),
        'Start: ' + PO_Text.formatMoment(issue.Start__c),
        'End: ' + PO_Text.formatMoment(issue.End__c),
        'Internal summary, not for customers: ' +
        (issue.Internal_Summary__c ?? 'none'),
        'A customer counts as affected with: ' +
        (rules == '' ? PO_CustomerFinder.NO_RULES : rules),
        'Customer subject: ' + (issue.Customer_Subject__c ?? 'none'),
        describeWording(issue)
      },
      '\n'
    );
  }

  private static String describeWording(PO_Service_Issue__c issue) {
    return PO_IssueFinder.hasApprovedWording(issue)
      ? 'Approved customer wording: ' + issue.Customer_Wording__c
      : 'Customer wording: not approved yet, so customers can not be told anything.';
  }
}
