/**
 * Backs Proactive_Service_Outreach action find_customers: target "apex://PO_FindCustomers".
 * Lists the customers an active issue may affect, with the reason for each. Read-only.
 */
public with sharing class PO_FindCustomers {
  private static final Integer PAGE_SIZE = 20;
  private static final Integer MAX_NAME_LENGTH = 50;

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Service Issue'
      description='Title of the service issue, part of it, or its record Id'
      required=true
    )
    public String issueRef;
    @InvocableVariable(
      label='Page'
      description='Page number, 1 for the first page'
    )
    public String page;
    @InvocableVariable(
      label='Customer Name'
      description='Name of one customer to look for in the list, or blank for the whole list'
    )
    public String customerName;
  }

  /** The customers, or why there are none. */
  public class Result {
    @InvocableVariable(
      label='Customer List'
      description='Rules, total, customers with reasons, and what is missing'
    )
    public String customerList = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, in plain words'
    )
    public String errorMessage = '';
  }

  /**
   * Find customers an active service issue may affect, twenty to a page, with the reason for each.
   * @param requests The requests
   * @return One result for each request
   */
  @InvocableMethod(
    label='PO Find Customers'
    description='Find customers an active service issue may affect, twenty to a page, with the reason for each'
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
      List<PO_Service_Issue__c> issues = new List<PO_Service_Issue__c>();
      for (Integer i = 0; i < results.size(); i++) {
        results[i].errorMessage = getProblem(matches[i]);
        if (results[i].errorMessage == '') {
          issues.add(matches[i].record);
        }
      }
      Map<Id, PO_Findings> findingsById = PO_CustomerFinder.find(issues, null);
      for (Integer i = 0; i < results.size(); i++) {
        if (results[i].errorMessage == '') {
          fill(
            results[i],
            matches[i].record,
            findingsById.get(matches[i].record.Id),
            requests[i]
          );
        }
      }
    } catch (QueryException noAccess) {
      for (Result result : results) {
        result.isSuccess = false;
        result.errorMessage = PO_Text.UNAVAILABLE;
      }
    }
    return results;
  }

  private static String getProblem(PO_IssueFinder.Match match) {
    if (match.record == null) {
      return match.errorMessage;
    }
    if (match.record.Status__c != PO_IssueFinder.ACTIVE) {
      return 'This issue is not active, so affected customers are not listed.';
    }
    return PO_CustomerFinder.describeRules(match.record) == ''
      ? PO_CustomerFinder.NO_RULES
      : '';
  }

  private static void fill(
    Result result,
    PO_Service_Issue__c issue,
    PO_Findings findings,
    Request request
  ) {
    if (!findings.isReadable) {
      result.errorMessage = PO_Text.UNAVAILABLE;
      return;
    }
    List<String> lines = new List<String>{
      'Issue: ' + issue.Name,
      'A customer is listed with: ' +
      PO_CustomerFinder.describeRules(issue) +
      '.'
    };
    lines.addAll(
      String.isBlank(request.customerName)
        ? getPage(findings, PO_Text.toPage(request.page))
        : search(findings, request.customerName)
    );
    lines.add(findings.getGaps());
    result.customerList = String.join(lines, '\n');
    result.isSuccess = true;
  }

  private static List<String> getPage(
    PO_Findings findings,
    Integer wantedPage
  ) {
    Integer total = findings.customers.size();
    Integer pages = PO_Text.countPages(total, PAGE_SIZE);
    Integer page = Math.min(wantedPage, pages);
    List<String> lines = new List<String>{
      'Found: ' +
      findings.getTotal() +
      '. Page ' +
      page +
      ' of ' +
      pages +
      '.'
    };
    Integer first = (page - 1) * PAGE_SIZE;
    for (Integer i = first; i < Math.min(total, first + PAGE_SIZE); i++) {
      lines.add(toLine(findings, i));
    }
    return lines;
  }

  private static List<String> search(PO_Findings findings, String name) {
    String wantedName = PO_Text.toLine(name, MAX_NAME_LENGTH);
    List<String> lines = new List<String>();
    for (Integer i = 0; i < findings.customers.size(); i++) {
      if (
        lines.size() < PAGE_SIZE &&
        findings.customers[i].getLabel().containsIgnoreCase(wantedName)
      ) {
        lines.add(toLine(findings, i));
      }
    }
    if (lines.isEmpty()) {
      return new List<String>{
        '"' +
        wantedName +
        '" is not among the ' +
        findings.getTotal() +
        ' found. This customer may still be affected.'
      };
    }
    lines.add(
      0,
      'Of ' + findings.getTotal() + ' found, these fit "' + wantedName + '":'
    );
    return lines;
  }

  /** Numbers stay the same as in the whole list, so that the user can choose by number. */
  private static String toLine(PO_Findings findings, Integer position) {
    return (position + 1) +
      '. ' +
      findings.customers[position].getLabel() +
      ': ' +
      findings.customers[position].getReason();
  }
}
