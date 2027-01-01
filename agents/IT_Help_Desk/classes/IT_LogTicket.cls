/**
 * Backs the log_ticket action. The only write in this agent: it logs a ticket of
 * the running user as a case. It never grants or approves access.
 */
public with sharing class IT_LogTicket {
  private static final String HIGH_PRIORITY = 'High';
  private static final String NOT_LOGGED = 'The ticket was not logged. ';

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What happened, to repeat to the employee'
    )
    public String message = '';
    @InvocableVariable(
      label='Ticket Number'
      description='Case number of the new ticket'
    )
    public String ticketNumber = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the ticket was logged'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Reason for the employee when it was not'
    )
    public String errorMessage = '';
  }

  /**
   * Logs tickets the employee has confirmed. Every rule is checked again.
   * @param requests the confirmed tickets
   * @return one result per request, in the same order
   */
  @InvocableMethod(
    label='Log IT Ticket'
    description='Log a confirmed IT ticket as a case for the running user'
  )
  public static List<Result> execute(List<IT_TicketRequest> requests) {
    List<Case> ownTickets = IT_OwnTickets.getRecent();
    Set<String> subjects = new Set<String>();
    List<Result> results = new List<Result>();
    List<Result> pending = new List<Result>();
    List<Case> tickets = new List<Case>();
    for (IT_TicketRequest request : requests) {
      Result result = new Result();
      results.add(result);
      try {
        IT_TicketRules.Ticket ticket = IT_TicketRules.check(request);
        IT_TicketRules.requireNew(ticket, ownTickets);
        if (!subjects.add(ticket.getSubject().toLowerCase())) {
          throw new IT_TicketRules.TicketException(
            'The same ticket was sent twice.'
          );
        }
        tickets.add(buildCase(ticket));
        pending.add(result);
      } catch (IT_TicketRules.TicketException e) {
        setError(result, e.getMessage());
      }
    }
    save(tickets, pending);
    return results;
  }

  private static Case buildCase(IT_TicketRules.Ticket ticket) {
    Case record = new Case(
      Subject = ticket.getSubject(),
      Description = ticket.getDetails() +
        (ticket.ticketType == IT_TicketRules.ACCESS
          ? '\n\nNot approved. A person must decide on this request.'
          : '') +
        '\n\nLogged through the IT Help Desk agent by ' +
        UserInfo.getName() +
        '.',
      IT_Ticket_Type__c = ticket.ticketType
    );
    if (ticket.ticketType == IT_TicketRules.INCIDENT && hasHighPriority()) {
      record.Priority = HIGH_PRIORITY;
    }
    return record;
  }

  /** Orgs can rename priorities. Then the org's own default is kept. */
  private static Boolean hasHighPriority() {
    for (
      Schema.PicklistEntry entry : Case.Priority.getDescribe()
        .getPicklistValues()
    ) {
      if (entry.isActive() && entry.getValue() == HIGH_PRIORITY) {
        return true;
      }
    }
    return false;
  }

  private static void save(List<Case> tickets, List<Result> pending) {
    if (tickets.isEmpty()) {
      return;
    }
    if (!canLogTickets()) {
      for (Result result : pending) {
        setError(result, 'You may not have access to log tickets.');
      }
      return;
    }
    Id queueId = findQueue();
    if (queueId != null) {
      for (Case ticket : tickets) {
        ticket.OwnerId = queueId;
      }
    }
    Database.DMLOptions options = new Database.DMLOptions();
    options.optAllOrNone = false;
    options.assignmentRuleHeader.useDefaultRule = queueId == null;
    options.emailHeader.triggerAutoResponseEmail = false;
    options.emailHeader.triggerUserEmail = true;
    report(
      Database.insert(tickets, options, AccessLevel.USER_MODE),
      tickets,
      pending
    );
  }

  private static Boolean canLogTickets() {
    return Schema.SObjectType.Case.isCreateable() &&
      Schema.SObjectType.Case.fields.IT_Ticket_Type__c.isCreateable();
  }

  private static void report(
    List<Database.SaveResult> saves,
    List<Case> tickets,
    List<Result> pending
  ) {
    Set<Id> savedIds = new Set<Id>();
    for (Database.SaveResult saved : saves) {
      if (saved.isSuccess()) {
        savedIds.add(saved.getId());
      }
    }
    Map<Id, Case> loggedById = IT_OwnTickets.getLogged(savedIds);
    for (Integer i = 0; i < saves.size(); i++) {
      if (saves[i].isSuccess()) {
        setLogged(pending[i], tickets[i], loggedById.get(saves[i].getId()));
      } else {
        // For admins, for example a validation rule. Not shown to the employee.
        System.debug(LoggingLevel.ERROR, 'IT_LogTicket: ' + saves[i]);
        setError(pending[i], 'Salesforce did not accept it.');
      }
    }
  }

  private static void setLogged(Result result, Case ticket, Case logged) {
    result.isSuccess = true;
    result.ticketNumber = logged.CaseNumber;
    result.message = 'Logged as ticket ' + logged.CaseNumber + '.';
    if (ticket.IT_Ticket_Type__c == IT_TicketRules.ACCESS) {
      result.message += ' Access is not approved yet: a person decides on the request.';
    }
    if (logged.OwnerId == UserInfo.getUserId()) {
      result.message +=
        ' No IT team is set up to receive tickets, so it is assigned to you. Please tell IT about it. ' +
        IT_Config.getItContact();
    }
    if (ticket.IT_Ticket_Type__c == IT_TicketRules.INCIDENT) {
      result.message +=
        ' Please also contact security now: ' + IT_Config.getSecurityContact();
    }
  }

  private static void setError(Result result, String reason) {
    result.errorMessage = NOT_LOGGED + reason;
    result.message =
      result.errorMessage +
      ' IT contact: ' +
      IT_Config.getItContact();
  }

  /** The queue in the settings, or null to use the case assignment rule. */
  private static Id findQueue() {
    String queueName = IT_Config.getSetting().Queue_API_Name__c;
    if (String.isBlank(queueName)) {
      return null;
    }
    List<QueueSobject> queues = [
      SELECT QueueId
      FROM QueueSobject
      WHERE SobjectType = 'Case' AND Queue.DeveloperName = :queueName.trim()
      WITH USER_MODE
      LIMIT 1
    ];
    return queues.isEmpty() ? null : queues[0].QueueId;
  }
}
