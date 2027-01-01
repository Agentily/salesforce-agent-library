/** Backs Opportunity_Strategy action read_opp_context — target: "apex://OS_ReadOppContext" */
public with sharing class OS_ReadOppContext {
  public class Request {
    @InvocableVariable(
      label='Opportunity Id'
      description='Opportunity record Id'
      required=true
    )
    public String opportunityId;
  }
  public class Result {
    @InvocableVariable(
      label='Opportunity Id'
      description='Echo of the requested Opportunity Id'
    )
    public String opportunityId;
    @InvocableVariable(
      label='Context'
      description='Compact plain-text deal context'
    )
    public String context;
    @InvocableVariable(
      label='Is Success'
      description='Whether the Opportunity context was built'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if the context could not be built'
    )
    public String errorMessage;
  }
  /**
   * Read an Opportunity plus its recent activity and return a compact deal context.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Read Opportunity Context'
    description='Read an Opportunity plus its recent activity and return a compact deal context'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      res.opportunityId = r.opportunityId;
      try {
        List<Opportunity> opps = [
          SELECT
            Id,
            Name,
            StageName,
            Amount,
            CloseDate,
            Probability,
            Type,
            Description,
            Account.Name,
            Account.Industry
          FROM Opportunity
          WHERE Id = :r.opportunityId
          WITH USER_MODE
          LIMIT 1
        ];
        if (opps.isEmpty()) {
          res.isSuccess = false;
          res.errorMessage = 'Opportunity not found: ' + r.opportunityId;
          res.context = 'No Opportunity found for Id ' + r.opportunityId;
          out.add(res);
          continue;
        }
        Opportunity opp = opps[0];

        List<OpportunityContactRole> roles = [
          SELECT Contact.Name, Role, IsPrimary
          FROM OpportunityContactRole
          WHERE OpportunityId = :opp.Id
          WITH USER_MODE
          ORDER BY IsPrimary DESC
          LIMIT 10
        ];

        List<Task> tasks = [
          SELECT Subject, Status, ActivityDate
          FROM Task
          WHERE WhatId = :opp.Id
          WITH USER_MODE
          ORDER BY CreatedDate DESC
          LIMIT 5
        ];

        List<Event> events = [
          SELECT Subject, ActivityDate
          FROM Event
          WHERE WhatId = :opp.Id
          WITH USER_MODE
          ORDER BY CreatedDate DESC
          LIMIT 5
        ];

        res.context = buildContext(opp, roles, tasks, events);
        res.isSuccess = true;
      } catch (Exception e) {
        res.isSuccess = false;
        res.errorMessage = safeMessage(e);
        if (res.context == null) {
          res.context = 'Unable to build context for Id ' + r.opportunityId;
        }
      }
      out.add(res);
    }
    return out;
  }

  private static String buildContext(
    Opportunity opp,
    List<OpportunityContactRole> roles,
    List<Task> tasks,
    List<Event> events
  ) {
    List<String> lines = new List<String>();
    lines.add('DEAL: ' + opp.Name);
    lines.add('Stage: ' + valueOrDash(opp.StageName));
    lines.add(
      'Amount: ' +
        (opp.Amount == null ? '-' : String.valueOf(opp.Amount)) +
        ' | Probability: ' +
        (opp.Probability == null ? '-' : String.valueOf(opp.Probability) + '%')
    );
    lines.add(
      'Close Date: ' +
        (opp.CloseDate == null ? '-' : String.valueOf(opp.CloseDate)) +
        ' | Type: ' +
        valueOrDash(opp.Type)
    );
    String acctName = opp.Account == null ? '-' : valueOrDash(opp.Account.Name);
    String acctInd = opp.Account == null
      ? '-'
      : valueOrDash(opp.Account.Industry);
    lines.add('Account: ' + acctName + ' | Industry: ' + acctInd);
    if (String.isNotBlank(opp.Description)) {
      lines.add('Notes: ' + truncate(opp.Description, 200));
    }

    lines.add('');
    lines.add('STAKEHOLDERS:');
    if (roles.isEmpty()) {
      lines.add('- none on record');
    } else {
      for (OpportunityContactRole ocr : roles) {
        String nm = ocr.Contact == null ? 'Unknown' : ocr.Contact.Name;
        lines.add(
          '- ' +
            nm +
            ' (' +
            valueOrDash(ocr.Role) +
            ')' +
            (ocr.IsPrimary ? ' [primary]' : '')
        );
      }
    }

    lines.add('');
    lines.add('RECENT ACTIVITY:');
    if (tasks.isEmpty() && events.isEmpty()) {
      lines.add('- none on record');
    } else {
      for (Task t : tasks) {
        lines.add(
          '- Task: ' +
            valueOrDash(t.Subject) +
            ' [' +
            valueOrDash(t.Status) +
            '] ' +
            (t.ActivityDate == null ? '' : String.valueOf(t.ActivityDate))
        );
      }
      for (Event ev : events) {
        lines.add(
          '- Event: ' +
            valueOrDash(ev.Subject) +
            ' ' +
            (ev.ActivityDate == null ? '' : String.valueOf(ev.ActivityDate))
        );
      }
    }

    String context = String.join(lines, '\n');
    return truncate(context, 1500);
  }

  private static String valueOrDash(String v) {
    return String.isBlank(v) ? '-' : v;
  }

  private static String truncate(String v, Integer max) {
    if (v == null) {
      return '';
    }
    return v.length() > max ? v.substring(0, max) : v;
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    return 'Something went wrong. You may not have access to this data.';
  }
}
