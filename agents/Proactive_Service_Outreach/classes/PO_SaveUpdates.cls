/**
 * Backs Proactive_Service_Outreach action save_updates: target "apex://PO_SaveUpdates".
 * Saves a confirmed batch as outreach records for review. Checks every rule again,
 * and saves only what the user agreed to. It never sends anything.
 */
public with sharing class PO_SaveUpdates {
  public static final String PREPARED = 'Prepared';
  public static final String SKIPPED = 'Skipped';
  private static final String NOT_SAVED = 'Nothing was saved. ';

  /** Counts what Salesforce accepted for one batch. */
  private class Tally {
    private Integer drafts = 0;
    private Integer skips = 0;
    private Integer refused = 0;

    private void add(PO_Outreach__c record, Database.SaveResult saved) {
      if (!saved.isSuccess()) {
        refused++;
      } else if (record.Status__c == PREPARED) {
        drafts++;
      } else {
        skips++;
      }
    }
  }

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Issue Id'
      description='Issue Id returned by PO_PrepareUpdates'
      required=true
    )
    public String issueId;
    @InvocableVariable(
      label='Contact Ids'
      description='Contact Ids returned by PO_PrepareUpdates'
      required=true
    )
    public String contactIds;
    @InvocableVariable(
      label='Confirmed Proposal'
      description='The exact text the user agreed to, from PO_PrepareUpdates'
      required=true
    )
    public String confirmedProposal;
  }

  /** What happened. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What was saved, to repeat to the user'
    )
    public String message = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, in plain words'
    )
    public String errorMessage = '';
  }

  /**
   * Save a confirmed batch of customer updates as outreach records for review. Sends nothing.
   * @param requests The requests
   * @return One result for each request
   */
  @InvocableMethod(
    label='PO Save Updates'
    description='Save a confirmed batch of customer updates as outreach records for review. Sends nothing'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<PO_OutreachWriter.Order> orders = new List<PO_OutreachWriter.Order>();
    for (Request request : requests) {
      results.add(new Result());
      PO_OutreachWriter.Order item = new PO_OutreachWriter.Order();
      item.issueRef = PO_Text.toId(
        request.issueId,
        PO_Service_Issue__c.SObjectType
      );
      item.contactIds = toContactIds(request.contactIds);
      orders.add(item);
    }
    try {
      saveAll(requests, PO_OutreachWriter.write(orders), results);
    } catch (PO_Text.OutreachException e) {
      failAll(results, NOT_SAVED + e.getMessage());
    } catch (QueryException noAccess) {
      failAll(results, NOT_SAVED + PO_Text.UNAVAILABLE);
    }
    return results;
  }

  private static Set<Id> toContactIds(String text) {
    Set<Id> contactIds = new Set<Id>();
    for (String part : (text ?? '').split(';')) {
      contactIds.add(PO_Text.toId(part, Contact.SObjectType));
    }
    contactIds.remove(null);
    return contactIds;
  }

  private static void saveAll(
    List<Request> requests,
    List<PO_OutreachWriter.Batch> batches,
    List<Result> results
  ) {
    List<PO_Outreach__c> records = new List<PO_Outreach__c>();
    List<Integer> positions = new List<Integer>();
    for (Integer i = 0; i < batches.size(); i++) {
      if (batches[i].errorMessage != '') {
        results[i].errorMessage = NOT_SAVED + batches[i].errorMessage;
      } else if (batches[i].getProposal() != requests[i].confirmedProposal) {
        results[i].errorMessage =
          NOT_SAVED +
          'The issue, its wording or these customers have changed since you saw the draft. Please prepare it again.';
      } else {
        for (PO_Outreach__c record : toRecords(batches[i])) {
          records.add(record);
          positions.add(i);
        }
      }
    }
    // The unique key stops a second draft, even if two people save together.
    List<Database.SaveResult> saved = Database.insert(
      records,
      false,
      AccessLevel.USER_MODE
    );
    Map<Integer, Tally> tallies = new Map<Integer, Tally>();
    for (Integer i = 0; i < saved.size(); i++) {
      if (!tallies.containsKey(positions[i])) {
        tallies.put(positions[i], new Tally());
      }
      tallies.get(positions[i]).add(records[i], saved[i]);
    }
    for (Integer position : tallies.keySet()) {
      report(
        results[position],
        batches[position].issue.Name,
        tallies.get(position)
      );
    }
  }

  private static List<PO_Outreach__c> toRecords(PO_OutreachWriter.Batch batch) {
    List<PO_Outreach__c> records = new List<PO_Outreach__c>();
    for (PO_OutreachWriter.Entry item : batch.drafts) {
      records.add(
        new PO_Outreach__c(
          Service_Issue__c = batch.issue.Id,
          Contact__c = item.contactId,
          Status__c = PREPARED,
          Draft_Subject__c = batch.subject,
          Draft_Message__c = batch.issue.Customer_Wording__c,
          Inclusion_Reason__c = item.reason,
          Outreach_Key__c = PO_SafetyChecks.getDraftKey(
            batch.issue.Id,
            item.contactId
          )
        )
      );
    }
    for (PO_OutreachWriter.Entry item : batch.skips) {
      records.add(
        new PO_Outreach__c(
          Service_Issue__c = batch.issue.Id,
          Contact__c = item.contactId,
          Status__c = SKIPPED,
          Skip_Reason__c = item.skipReason,
          Inclusion_Reason__c = item.reason,
          Outreach_Key__c = PO_SafetyChecks.getSkipKey(
            batch.issue.Id,
            item.contactId
          )
        )
      );
    }
    return records;
  }

  private static void report(Result result, String issueTitle, Tally counts) {
    if (counts.drafts == 0) {
      result.errorMessage =
        NOT_SAVED +
        'Salesforce did not accept the drafts. Someone may have prepared them already.';
      return;
    }
    List<String> parts = new List<String>{
      'Saved ' +
      PO_Text.count(counts.drafts, 'draft') +
      ' for review for the issue "' +
      issueTitle +
      '".'
    };
    if (counts.skips > 0) {
      parts.add(
        PO_Text.count(counts.skips, 'customer') + ' recorded as skipped.'
      );
    }
    if (counts.refused > 0) {
      parts.add(
        PO_Text.count(counts.refused, 'record') +
        ' not saved: Salesforce did not accept it, or someone prepared it already.'
      );
    }
    parts.add('Nothing was sent.');
    result.isSuccess = true;
    result.message = String.join(parts, ' ');
  }

  private static void failAll(List<Result> results, String errorMessage) {
    for (Result result : results) {
      result.isSuccess = false;
      result.errorMessage = errorMessage;
    }
  }
}
