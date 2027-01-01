/**
 * Backs Complaint_Handling action get_complaint: target "apex://CH_GetComplaint".
 * Explains one complaint: status, due dates, notes, drafts and changes. Read-only.
 */
public with sharing class CH_GetComplaint {
  private static final Integer MAX_LINES = 10;
  private static final Integer MAX_NOTE_LENGTH = 500;

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Complaint'
      description='Complaint number, record Id or customer name'
      required=true
    )
    public String complaintRef;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Complaint Detail'
      description='The facts on the complaint'
    )
    public String complaintDetail = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, to tell the user'
    )
    public String errorMessage = '';
  }

  /**
   * Gets complaints.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='CH Get Complaint'
    description='Get one complaint\'s status, due dates, notes, saved drafts and history. Read-only'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<String> references = new List<String>();
    for (Request request : requests) {
      results.add(new Result());
      references.add(request.complaintRef);
    }
    try {
      List<CH_ComplaintFinder.Match> matches = CH_ComplaintFinder.find(
        references
      );
      Set<Id> complaintIds = new Set<Id>();
      for (CH_ComplaintFinder.Match match : matches) {
        if (match.record != null) {
          complaintIds.add(match.record.Id);
        }
      }
      Map<Id, List<String>> entries = loadEntries(complaintIds);
      Map<Id, List<String>> changes = loadChanges(complaintIds);
      for (Integer i = 0; i < results.size(); i++) {
        CH_Complaint__c record = matches[i].record;
        results[i].errorMessage = matches[i].errorMessage;
        results[i].isSuccess = record != null;
        if (record != null) {
          results[i].complaintDetail = describe(
            record,
            entries.get(record.Id),
            changes.get(record.Id)
          );
        }
      }
    } catch (CH_TextRules.ComplaintException e) {
      failAll(results, e.getMessage());
    } catch (QueryException e) {
      failAll(results, CH_TextRules.UNAVAILABLE);
    }
    return results;
  }

  private static String describe(
    CH_Complaint__c record,
    List<String> entries,
    List<String> changes
  ) {
    List<String> lines = new List<String>{
      'Complaint: ' + record.Name,
      'Status: ' + record.Status__c,
      'Customer: ' + CH_ComplaintFinder.getCustomer(record),
      'Case: ' + (record.Case__r?.CaseNumber ?? 'none'),
      'Category: ' + record.Category__c,
      'Received: ' +
      CH_TextRules.formatDay(record.Received_Date__c) +
      ', channel ' +
      record.Channel__c,
      'What the customer says happened: ' + record.What_Happened__c,
      'Outcome the customer wants: ' + record.Desired_Outcome__c,
      CH_Deadlines.describe(
        'Acknowledgement',
        record.Acknowledgement_Due_Date__c,
        record.Acknowledgement_Sent_Date__c
      ),
      CH_Deadlines.describe(
        'Final response',
        record.Final_Response_Due_Date__c,
        record.Final_Response_Sent_Date__c
      ),
      'Decision, recorded by a person: ' +
      (record.Decision__c ?? 'not recorded'),
      'Flagged for a person to review: ' +
      (record.Needs_Person_Review__c ? 'Yes' : 'No')
    };
    if (record.Sample_Deadlines__c) {
      lines.add(
        'These are SAMPLE due dates, not your company\'s own rules or a legal deadline.'
      );
    }
    lines.add(
      'Logged by ' +
        record.CreatedBy.Name +
        ' on ' +
        record.CreatedDate.format('d MMM yyyy')
    );
    lines.add('Notes and saved drafts, newest first:' + toBullets(entries));
    lines.add('Recorded changes, newest first:' + toBullets(changes));
    return String.join(lines, '\n');
  }

  private static String toBullets(List<String> items) {
    return items.isEmpty() ? ' none' : '\n- ' + String.join(items, '\n- ');
  }

  private static Map<Id, List<String>> loadEntries(Set<Id> complaintIds) {
    Map<Id, List<String>> found = prepare(complaintIds);
    if (complaintIds.isEmpty()) {
      return found;
    }
    for (CH_Complaint_Entry__c entry : [
      SELECT Complaint__c, Type__c, Details__c, CreatedDate, CreatedBy.Name
      FROM CH_Complaint_Entry__c
      WHERE Complaint__c IN :complaintIds
      WITH USER_MODE
      ORDER BY CreatedDate DESC, Name DESC
      LIMIT 2000
    ]) {
      addLine(
        found.get(entry.Complaint__c),
        entry.CreatedDate.format('d MMM yyyy') +
          ', ' +
          entry.CreatedBy.Name +
          ', ' +
          entry.Type__c +
          ': ' +
          (entry.Type__c == 'Note'
            ? entry.Details__c.abbreviate(MAX_NOTE_LENGTH)
            : 'saved, not sent by the agent. The full text is on the record.')
      );
    }
    return found;
  }

  private static Map<Id, List<String>> loadChanges(Set<Id> complaintIds) {
    Map<Id, List<String>> found = prepare(complaintIds);
    if (complaintIds.isEmpty()) {
      return found;
    }
    Map<String, SObjectField> fields = CH_Complaint__c.SObjectType.getDescribe(
        SObjectDescribeOptions.DEFERRED
      )
      .fields.getMap();
    for (CH_Complaint__History change : [
      SELECT ParentId, Field, OldValue, NewValue, CreatedDate, CreatedBy.Name
      FROM CH_Complaint__History
      WHERE ParentId IN :complaintIds
      WITH USER_MODE
      ORDER BY CreatedDate DESC
      LIMIT 2000
    ]) {
      // "created" and owner changes are not fields of this object.
      if (fields.containsKey(change.Field)) {
        addLine(
          found.get(change.ParentId),
          change.CreatedDate.format('d MMM yyyy') +
            ', ' +
            change.CreatedBy.Name +
            ', ' +
            fields.get(change.Field).getDescribe().getLabel() +
            ': from ' +
            toText(change.OldValue) +
            ' to ' +
            toText(change.NewValue)
        );
      }
    }
    return found;
  }

  private static Map<Id, List<String>> prepare(Set<Id> complaintIds) {
    Map<Id, List<String>> found = new Map<Id, List<String>>();
    for (Id complaintId : complaintIds) {
      found.put(complaintId, new List<String>());
    }
    return found;
  }

  private static void addLine(List<String> lines, String line) {
    if (lines.size() < MAX_LINES) {
      lines.add(line);
    } else if (lines.size() == MAX_LINES) {
      lines.add('Older ones are on the record.');
    }
  }

  @TestVisible
  private static String toText(Object value) {
    if (value == null) {
      return 'blank';
    }
    if (value instanceof Boolean) {
      return (Boolean) value ? 'Yes' : 'No';
    }
    return value instanceof Date
      ? CH_TextRules.formatDay((Date) value)
      : value instanceof Datetime
          ? CH_TextRules.formatDay(((Datetime) value).dateGmt())
          : String.valueOf(value);
  }

  private static void failAll(List<Result> results, String errorMessage) {
    for (Result result : results) {
      result.isSuccess = false;
      result.errorMessage = errorMessage;
    }
  }
}
