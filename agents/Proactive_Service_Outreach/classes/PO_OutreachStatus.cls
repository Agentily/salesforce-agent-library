/**
 * Backs Proactive_Service_Outreach action outreach_status: target "apex://PO_OutreachStatus".
 * Shows the outreach prepared for one issue, and who was skipped and why. Read-only.
 */
public with sharing class PO_OutreachStatus {
  private static final Integer MAX_RECORDS = 5000;
  private static final Integer MAX_LISTED = 30;

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Service Issue'
      description='Title of the service issue, part of it, or its record Id'
      required=true
    )
    public String issueRef;
  }

  /** The status, or why there is none. */
  public class Result {
    @InvocableVariable(
      label='Status Report'
      description='Counts by status and skip reason, and the customers'
    )
    public String statusReport = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, in plain words'
    )
    public String errorMessage = '';
  }

  /**
   * Show which customer updates were prepared or skipped for one service issue, and why.
   * @param requests The requests
   * @return One result for each request
   */
  @InvocableMethod(
    label='PO Outreach Status'
    description='Show which customer updates were prepared or skipped for one service issue, and why'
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
      Map<Id, List<PO_Outreach__c>> recordsByIssue = getRecords(matches);
      for (Integer i = 0; i < results.size(); i++) {
        PO_Service_Issue__c issue = matches[i].record;
        results[i].isSuccess = issue != null;
        results[i].errorMessage = matches[i].errorMessage;
        results[i].statusReport = issue == null
          ? ''
          : describe(issue, recordsByIssue.get(issue.Id));
      }
    } catch (QueryException noAccess) {
      for (Result result : results) {
        result.isSuccess = false;
        result.errorMessage = PO_Text.UNAVAILABLE;
      }
    }
    return results;
  }

  private static Map<Id, List<PO_Outreach__c>> getRecords(
    List<PO_IssueFinder.Match> matches
  ) {
    Map<Id, List<PO_Outreach__c>> recordsByIssue = new Map<Id, List<PO_Outreach__c>>();
    for (PO_IssueFinder.Match match : matches) {
      if (match.record != null) {
        recordsByIssue.put(match.record.Id, new List<PO_Outreach__c>());
      }
    }
    if (recordsByIssue.isEmpty()) {
      return recordsByIssue;
    }
    for (PO_Outreach__c record : [
      SELECT
        Service_Issue__c,
        Contact__r.Name,
        Status__c,
        Skip_Reason__c,
        Inclusion_Reason__c,
        CreatedDate,
        Name
      FROM PO_Outreach__c
      WHERE Service_Issue__c IN :recordsByIssue.keySet()
      WITH USER_MODE
      ORDER BY CreatedDate DESC, Name
      LIMIT :MAX_RECORDS
    ]) {
      recordsByIssue.get(record.Service_Issue__c).add(record);
    }
    return recordsByIssue;
  }

  private static String describe(
    PO_Service_Issue__c issue,
    List<PO_Outreach__c> records
  ) {
    Map<String, Integer> countsByStatus = new Map<String, Integer>();
    List<String> customers = new List<String>();
    Set<Id> draftedIds = new Set<Id>();
    for (PO_Outreach__c record : records) {
      if (
        record.Contact__c != null &&
        record.Status__c != PO_SaveUpdates.SKIPPED
      ) {
        draftedIds.add(record.Contact__c);
      }
    }
    for (PO_Outreach__c record : records) {
      if (
        record.Status__c == PO_SaveUpdates.SKIPPED &&
        draftedIds.contains(record.Contact__c)
      ) {
        // Skipped once, but drafted later: only the draft counts.
        continue;
      }
      String status =
        record.Status__c +
        (record.Skip_Reason__c == null
          ? ''
          : ' (' + record.Skip_Reason__c.toLowerCase() + ')');
      countsByStatus.put(status, (countsByStatus.get(status) ?? 0) + 1);
      if (customers.size() < MAX_LISTED) {
        customers.add(
          '- ' +
            record.Name +
            ', ' +
            (record.Contact__r?.Name ?? 'a contact you can not see') +
            ': ' +
            status +
            ' on ' +
            PO_Text.formatMoment(record.CreatedDate) +
            '. Affected because: ' +
            (record.Inclusion_Reason__c ?? 'not recorded')
        );
      }
    }
    List<String> lines = new List<String>{
      'Issue: ' +
      issue.Name +
      ' (' +
      issue.Status__c +
      ')',
      'Outreach records you can see: ' +
      (records.size() == MAX_RECORDS ? 'at least ' : '') +
      records.size() +
      '. Colleagues may have prepared others that are not shared with you.'
    };
    for (String status : countsByStatus.keySet()) {
      lines.add(status + ': ' + countsByStatus.get(status));
    }
    if (records.size() > MAX_LISTED) {
      lines.add('The newest ' + MAX_LISTED + ' are listed here:');
    }
    lines.addAll(customers);
    lines.add('This agent sent none of them.');
    return String.join(lines, '\n');
  }
}
