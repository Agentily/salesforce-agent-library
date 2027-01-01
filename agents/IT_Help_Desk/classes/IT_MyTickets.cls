/** Backs the get_my_tickets action: status of the running user's own tickets. */
public with sharing class IT_MyTickets {
  private static final String ALL = 'all';
  private static final Integer MAX_SHOWN = 10;
  private static final Integer NUMBER_LENGTH = 8;
  private static final Integer MAX_COMMENT = 500;

  /** Input of the action. There is no input for the person, on purpose. */
  public class Request {
    @InvocableVariable(
      label='Ticket Number'
      description='Ticket number given by the employee, or all for the newest'
      required=true
    )
    public String ticketNumber;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Tickets'
      description='Type, status, subject and latest published update of each ticket'
    )
    public String tickets = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether a ticket of this employee was found'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Reason for the employee when nothing was found'
    )
    public String errorMessage = '';
  }

  /**
   * Gets the status of the running user's own tickets. A ticket of someone else
   * gets the same answer as one that does not exist.
   * @param requests a ticket number or all
   * @return one result per request, in the same order
   */
  @InvocableMethod(
    label='Get My IT Tickets'
    description='Get the status of IT tickets logged by the running user'
  )
  public static List<Result> execute(List<Request> requests) {
    Set<String> wantedNumbers = new Set<String>();
    Boolean wantsAll = false;
    for (Request request : requests) {
      if (isAll(request)) {
        wantsAll = true;
      } else {
        wantedNumbers.add(normalize(request.ticketNumber));
      }
    }
    List<Case> recent = wantsAll ? IT_OwnTickets.getRecent() : new List<Case>();
    Map<String, Case> ticketsByNumber = new Map<String, Case>();
    for (Case ticket : IT_OwnTickets.getByNumber(wantedNumbers)) {
      ticketsByNumber.put(ticket.CaseNumber, ticket);
    }
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Case found = isAll(request)
        ? null
        : ticketsByNumber.get(normalize(request.ticketNumber));
      List<Case> shown = found == null
        ? new List<Case>()
        : new List<Case>{ found };
      results.add(describe(isAll(request) ? recent : shown, isAll(request)));
    }
    return results;
  }

  private static Boolean isAll(Request request) {
    return String.isBlank(request.ticketNumber) ||
      request.ticketNumber.trim().equalsIgnoreCase(ALL);
  }

  private static String normalize(String ticketNumber) {
    String digits = ticketNumber.replaceAll('[^0-9]', '');
    return digits.leftPad(NUMBER_LENGTH, '0');
  }

  private static Result describe(List<Case> tickets, Boolean isList) {
    Result result = new Result();
    if (tickets.isEmpty()) {
      result.errorMessage = isList
        ? 'You have not logged any IT tickets.'
        : 'You have no IT ticket with that number.';
      return result;
    }
    List<String> lines = new List<String>();
    for (Case ticket : tickets) {
      if (lines.size() < MAX_SHOWN) {
        lines.add(describe(ticket));
      }
    }
    if (tickets.size() > MAX_SHOWN) {
      lines.add('Only the newest ' + MAX_SHOWN + ' tickets are listed.');
    }
    result.tickets = String.join(lines, '\n');
    result.isSuccess = true;
    return result;
  }

  private static String describe(Case ticket) {
    String line =
      'Ticket ' +
      ticket.CaseNumber +
      ', status ' +
      ticket.Status +
      (ticket.IsClosed ? ' (closed)' : ' (open)') +
      ', logged ' +
      IT_TicketRules.formatDate(ticket.CreatedDate.date()) +
      ', ' +
      ticket.Subject;
    for (CaseComment comment : ticket.CaseComments) {
      line +=
        '. Latest update, ' +
        IT_TicketRules.formatDate(comment.CreatedDate.date()) +
        ': ' +
        comment.CommentBody.replaceAll('\\s+', ' ').abbreviate(MAX_COMMENT);
    }
    return line;
  }
}
