/**
 * Backs Proactive_Service_Outreach action list_issues: target "apex://PO_ListIssues".
 * Lists active service issues, ten to a page. Read-only.
 */
public with sharing class PO_ListIssues {
  private static final Integer PAGE_SIZE = 10;

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Page'
      description='Page number, 1 for the first page'
    )
    public String page;
  }

  /** The list, or why there is none. */
  public class Result {
    @InvocableVariable(
      label='Issue List'
      description='Active issues with product, keyword, dates and approval of the wording'
    )
    public String issueList = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, in plain words'
    )
    public String errorMessage = '';
  }

  /**
   * List active service issues, newest first.
   * @param requests The requests
   * @return One result for each request
   */
  @InvocableMethod(
    label='PO List Issues'
    description='List active service issues, newest first'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    String error = '';
    List<PO_Service_Issue__c> issues = new List<PO_Service_Issue__c>();
    try {
      issues = PO_IssueFinder.getActive();
    } catch (QueryException noAccess) {
      error = PO_Text.UNAVAILABLE;
    }
    for (Request request : requests) {
      Result result = new Result();
      result.isSuccess = error == '';
      result.errorMessage = error;
      result.issueList = error == ''
        ? describe(issues, PO_Text.toPage(request.page))
        : '';
      results.add(result);
    }
    return results;
  }

  private static String describe(
    List<PO_Service_Issue__c> issues,
    Integer wantedPage
  ) {
    Integer pages = PO_Text.countPages(issues.size(), PAGE_SIZE);
    Integer page = Math.min(wantedPage, pages);
    List<String> lines = new List<String>{
      'Active service issues you can see: ' +
      issues.size() +
      '. Page ' +
      page +
      ' of ' +
      pages +
      '.'
    };
    Integer first = (page - 1) * PAGE_SIZE;
    for (
      Integer i = first; i < Math.min(issues.size(), first + PAGE_SIZE); i++
    ) {
      PO_Service_Issue__c issue = issues[i];
      lines.add(
        '- ' +
          issue.Name +
          ' | product: ' +
          (issue.Product__r?.Name ?? 'none') +
          ' | keyword: ' +
          (issue.Keyword__c ?? 'none') +
          ' | start: ' +
          PO_Text.formatMoment(issue.Start__c) +
          ' | end: ' +
          PO_Text.formatMoment(issue.End__c) +
          ' | customer wording: ' +
          (PO_IssueFinder.hasApprovedWording(issue)
            ? 'approved'
            : 'not approved yet')
      );
    }
    return String.join(lines, '\n');
  }
}
