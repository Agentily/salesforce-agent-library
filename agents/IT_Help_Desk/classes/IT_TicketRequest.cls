/** What the employee wants to log. Input of both IT_CheckTicket and IT_LogTicket. */
public with sharing class IT_TicketRequest {
  @InvocableVariable(
    label='Ticket Type'
    description='IT problem, Access request or Security incident'
    required=true
  )
  public String ticketType;
  @InvocableVariable(
    label='Summary'
    description='What is wrong or what happened. For an access request, the system.'
    required=true
  )
  public String summary;
  @InvocableVariable(
    label='Tried'
    description='What the employee already tried. Only for an IT problem.'
  )
  public String tried;
  @InvocableVariable(
    label='Impact'
    description='How it affects their work. Needed for an IT problem.'
  )
  public String impact;
  @InvocableVariable(
    label='Reason'
    description='Why access is needed. Needed for an access request.'
  )
  public String reason;
  @InvocableVariable(
    label='Needed By'
    description='Date access is needed by, yyyy-MM-dd. Needed for an access request.'
  )
  public String neededBy;
}
