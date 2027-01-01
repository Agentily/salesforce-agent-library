/** Backs the check_ticket action. Checks a ticket and words it. Saves nothing. */
public with sharing class IT_CheckTicket {
  /** Output of the action. */
  public class Result {
    @InvocableVariable(label='Checked Type' description='Matched ticket type')
    public String checkedType = '';
    @InvocableVariable(label='Checked Summary' description='Checked summary')
    public String checkedSummary = '';
    @InvocableVariable(
      label='Checked Tried'
      description='Checked text on what was tried'
    )
    public String checkedTried = '';
    @InvocableVariable(
      label='Checked Impact'
      description='Checked effect on work'
    )
    public String checkedImpact = '';
    @InvocableVariable(
      label='Checked Reason'
      description='Checked reason for access'
    )
    public String checkedReason = '';
    @InvocableVariable(
      label='Checked Needed By'
      description='Checked date, yyyy-MM-dd'
    )
    public String checkedNeededBy = '';
    @InvocableVariable(
      label='Proposal'
      description='Ticket details for the employee to confirm'
    )
    public String proposal = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the ticket passed the checks'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Reason for the employee when it did not'
    )
    public String errorMessage = '';
  }

  /**
   * Checks tickets before the employee is asked to confirm.
   * @param requests the tickets to check
   * @return one result per request, in the same order
   */
  @InvocableMethod(
    label='Check IT Ticket'
    description='Check an IT ticket and word it for confirmation, without saving anything'
  )
  public static List<Result> execute(List<IT_TicketRequest> requests) {
    List<Case> ownTickets = IT_OwnTickets.getRecent();
    List<Result> results = new List<Result>();
    for (IT_TicketRequest request : requests) {
      Result result = new Result();
      try {
        IT_TicketRules.Ticket ticket = IT_TicketRules.check(request);
        IT_TicketRules.requireNew(ticket, ownTickets);
        result = describe(ticket);
      } catch (IT_TicketRules.TicketException e) {
        result.errorMessage = e.getMessage();
      }
      results.add(result);
    }
    return results;
  }

  private static Result describe(IT_TicketRules.Ticket ticket) {
    Result result = new Result();
    result.checkedType = ticket.ticketType;
    result.checkedSummary = ticket.summary;
    result.checkedTried = ticket.tried;
    result.checkedImpact = ticket.impact;
    result.checkedReason = ticket.reason;
    result.checkedNeededBy = ticket.neededBy == null
      ? ''
      : IT_TicketRules.toIsoDate(ticket.neededBy);
    result.proposal =
      ticket.getDetails() +
      (ticket.secretRemoved ? '\nNote: ' + IT_TicketRules.SECRET_NOTE : '');
    result.isSuccess = true;
    return result;
  }
}
