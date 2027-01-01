/**
 * Backs Complaint_Handling action list_due_complaints: target "apex://CH_ListDueComplaints".
 * Lists overdue and soon-due complaints that the user can see. Read-only.
 */
public with sharing class CH_ListDueComplaints {
  private static final Integer PAGE_SIZE = 10;
  private static final Integer MAX_DAYS_AHEAD = 60;
  private static final Integer MAX_RECORDS = 2000;
  private static final Integer MAX_FLAGGED = 20;

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Days Ahead'
      description='Days ahead to look, 0 to 60, or blank for the company setting'
    )
    public String daysAhead;
    @InvocableVariable(
      label='Page'
      description='Page number, ten complaints to a page'
    )
    public String page;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Complaint List'
      description='The complaints, most urgent first'
    )
    public String complaintList = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, to tell the user'
    )
    public String errorMessage = '';
  }

  /**
   * Lists due complaints.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='CH List Due Complaints'
    description='List overdue and soon-due complaints that the user can see, most urgent first. Read-only'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    try {
      Integer defaultDays = CH_Deadlines.getSetting()
        .Soon_Due_Days__c.intValue();
      List<Integer> windows = new List<Integer>();
      Integer longest = 0;
      for (Request request : requests) {
        results.add(new Result());
        Integer days = String.isBlank(request.daysAhead)
          ? defaultDays
          : toNumber(request.daysAhead);
        windows.add(days);
        longest = Math.max(longest, days ?? 0);
      }
      List<CH_Complaint__c> records = loadDue(longest);
      String flagged = describeFlagged();
      for (Integer i = 0; i < requests.size(); i++) {
        if (windows[i] == null || windows[i] > MAX_DAYS_AHEAD) {
          results[i].errorMessage =
            'I can look from 0 to ' +
            MAX_DAYS_AHEAD +
            ' days ahead.';
        } else {
          results[i].isSuccess = true;
          results[i].complaintList = describe(
            records,
            windows[i],
            Math.max(1, toNumber(requests[i].page) ?? 1),
            flagged
          );
        }
      }
    } catch (CH_TextRules.ComplaintException e) {
      return failAll(requests, e.getMessage());
    } catch (QueryException e) {
      return failAll(requests, CH_TextRules.UNAVAILABLE);
    }
    return results;
  }

  /** One complaint, sorted by the first thing that is still due. */
  private class Item implements Comparable {
    private CH_Complaint__c record;
    private Date firstDue;

    private Item(CH_Complaint__c record) {
      this.record = record;
      // Once the final response is sent, nothing is due any more.
      this.firstDue = record.Acknowledgement_Sent_Date__c == null &&
        record.Acknowledgement_Due_Date__c < record.Final_Response_Due_Date__c
        ? record.Acknowledgement_Due_Date__c
        : record.Final_Response_Due_Date__c;
    }

    /**
     * Orders by due date, then by number.
     * @param other Another item
     * @return Less than 0 if this one comes first
     */
    public Integer compareTo(Object other) {
      Item second = (Item) other;
      Integer days = second.firstDue.daysBetween(this.firstDue);
      return days == 0 ? record.Name.compareTo(second.record.Name) : days;
    }
  }

  private static String describe(
    List<CH_Complaint__c> records,
    Integer daysAhead,
    Integer page,
    String flagged
  ) {
    Date lastDay = Date.today().addDays(daysAhead);
    List<Item> items = new List<Item>();
    Integer overdue = 0;
    for (CH_Complaint__c record : records) {
      Item candidate = new Item(record);
      if (candidate.firstDue <= lastDay) {
        items.add(candidate);
        overdue += candidate.firstDue < Date.today() ? 1 : 0;
      }
    }
    items.sort();
    Integer pages = Math.max(
      1,
      (Integer) Math.ceil((Decimal) items.size() / PAGE_SIZE)
    );
    Integer shownPage = Math.min(page, pages);
    List<String> lines = new List<String>{
      'Open complaints you can see that are overdue: ' +
      overdue +
      '. Due from today until ' +
      CH_TextRules.formatDay(lastDay) +
      ': ' +
      (items.size() - overdue) +
      '. Page ' +
      shownPage +
      ' of ' +
      pages +
      '.'
    };
    for (
      Integer i = (shownPage - 1) * PAGE_SIZE;
      i < Math.min(shownPage * PAGE_SIZE, items.size());
      i++
    ) {
      lines.add((i + 1) + '. ' + describe(items[i].record));
    }
    lines.add(flagged);
    if (records.size() == MAX_RECORDS) {
      lines.add(
        'Warning: only the first ' +
          MAX_RECORDS +
          ' complaints were read, so this list may be incomplete.'
      );
    }
    return String.join(lines, '\n');
  }

  private static String describe(CH_Complaint__c record) {
    return CH_ComplaintFinder.describe(record) +
      '. ' +
      CH_Deadlines.describe(
        'Acknowledgement',
        record.Acknowledgement_Due_Date__c,
        record.Acknowledgement_Sent_Date__c
      ) +
      '. ' +
      CH_Deadlines.describe(
        'Final response',
        record.Final_Response_Due_Date__c,
        null
      ) +
      '.' +
      (record.Sample_Deadlines__c ? ' SAMPLE due dates.' : '') +
      (record.Needs_Person_Review__c ? ' Flagged for a person to review.' : '');
  }

  private static List<CH_Complaint__c> loadDue(Integer daysAhead) {
    Date lastDay = Date.today().addDays(Math.min(daysAhead, MAX_DAYS_AHEAD));
    return [
      SELECT
        Name,
        Account__r.Name,
        Contact__r.Name,
        Category__c,
        Status__c,
        Received_Date__c,
        Acknowledgement_Due_Date__c,
        Final_Response_Due_Date__c,
        Acknowledgement_Sent_Date__c,
        Needs_Person_Review__c,
        Sample_Deadlines__c
      FROM CH_Complaint__c
      WHERE
        Status__c != :CH_ComplaintFinder.CLOSED
        AND Final_Response_Sent_Date__c = NULL
        AND (Final_Response_Due_Date__c <= :lastDay
        OR (Acknowledgement_Sent_Date__c = NULL
        AND Acknowledgement_Due_Date__c <= :lastDay))
      WITH USER_MODE
      ORDER BY Final_Response_Due_Date__c, Name
      LIMIT :MAX_RECORDS
    ];
  }

  private static String describeFlagged() {
    List<String> numbers = new List<String>();
    for (CH_Complaint__c record : [
      SELECT Name
      FROM CH_Complaint__c
      WHERE
        Status__c != :CH_ComplaintFinder.CLOSED
        AND Needs_Person_Review__c = TRUE
      WITH USER_MODE
      ORDER BY Received_Date__c, Name
      LIMIT :MAX_FLAGGED
    ]) {
      numbers.add(record.Name);
    }
    return 'Open complaints flagged for a person to review, whatever their due date: ' +
      (numbers.isEmpty() ? 'none' : String.join(numbers, ', ')) +
      (numbers.size() == MAX_FLAGGED ? ' and maybe more' : '') +
      '.';
  }

  private static Integer toNumber(String value) {
    String wanted = CH_TextRules.clean(value);
    return Pattern.matches('\\d{1,4}', wanted) ? Integer.valueOf(wanted) : null;
  }

  private static List<Result> failAll(
    List<Request> requests,
    String errorMessage
  ) {
    List<Result> results = new List<Result>();
    for (Integer i = 0; i < requests.size(); i++) {
      Result result = new Result();
      result.errorMessage = errorMessage;
      results.add(result);
    }
    return results;
  }
}
