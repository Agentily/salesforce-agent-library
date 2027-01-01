/**
 * The rules for every ticket, used both before the employee confirms and again
 * before saving. Change limits and wording here.
 */
public with sharing class IT_TicketRules {
  public static final String PROBLEM = 'IT problem';
  public static final String ACCESS = 'Access request';
  public static final String INCIDENT = 'Security incident';
  public static final Integer MAX_DAYS_AHEAD = 365;
  public static final String SECRET_NOTE = 'Something that looked like a password or code was removed. Never share these with anyone. If it was real, change it.';

  private static final Integer MAX_LENGTH = 1000;
  private static final Integer MAX_SUBJECT = 255;
  private static final String NOTHING_TRIED = 'Nothing yet';

  /** A rule that was not met. The message is safe to show to the employee. */
  public class TicketException extends Exception {
  }

  /** A ticket that passed every rule. */
  public class Ticket {
    public String ticketType;
    public String summary;
    public String tried = '';
    public String impact = '';
    public String reason = '';
    public Date neededBy;
    public Boolean secretRemoved = false;

    /**
     * Words the subject. Two tickets with the same subject are the same ticket.
     * @return the case subject
     */
    public String getSubject() {
      return (ticketType + ': ' + summary).abbreviate(MAX_SUBJECT);
    }

    /**
     * Words the details, for the employee to confirm and for the case.
     * @return one detail per line
     */
    public String getDetails() {
      List<String> lines = new List<String>{
        (ticketType == ACCESS ? 'System' : ticketType) +
        ': ' +
        summary
      };
      if (ticketType == PROBLEM) {
        lines.add('Already tried: ' + tried);
      }
      if (String.isNotBlank(impact)) {
        lines.add('Effect on work: ' + impact);
      }
      if (ticketType == ACCESS) {
        lines.add('Reason: ' + reason);
        lines.add('Needed by: ' + formatDate(neededBy));
      }
      return String.join(lines, '\n');
    }
  }

  /**
   * Checks one request.
   * @param request what the employee wants to log
   * @return the checked ticket, without anything that looks like a secret
   * @throws TicketException if a rule is not met
   */
  public static Ticket check(IT_TicketRequest request) {
    Ticket ticket = new Ticket();
    ticket.ticketType = matchType(request.ticketType);
    ticket.summary = cleanText(request.summary, ticket);
    if (ticket.ticketType == ACCESS) {
      requireText(ticket.summary, 'Say which system you need access to.');
      ticket.reason = cleanText(request.reason, ticket);
      requireText(ticket.reason, 'Say why you need access.');
      ticket.neededBy = parseNeededBy(request.neededBy);
      return ticket;
    }
    requireText(ticket.summary, 'Say in a few words what happened.');
    ticket.impact = cleanText(request.impact, ticket);
    if (ticket.ticketType == PROBLEM) {
      requireText(ticket.impact, 'Say how the problem affects your work.');
      ticket.tried = cleanText(request.tried, ticket);
      if (String.isBlank(ticket.tried)) {
        ticket.tried = NOTHING_TRIED;
      }
    }
    return ticket;
  }

  /**
   * Stops the same ticket being logged twice. An access request counts as the same
   * while an earlier one for that system is open; anything else, for a day.
   * @param ticket the checked ticket
   * @param ownTickets earlier tickets of the running user
   * @throws TicketException if there is already such a ticket
   */
  public static void requireNew(Ticket ticket, List<Case> ownTickets) {
    Datetime yesterday = Datetime.now().addDays(-1);
    for (Case earlier : ownTickets) {
      if (
        !earlier.IsClosed &&
        ticket.getSubject().equalsIgnoreCase(earlier.Subject) &&
        (ticket.ticketType == ACCESS ||
        earlier.CreatedDate > yesterday)
      ) {
        throw new TicketException(
          'You already have an open ticket for this: ' +
            earlier.CaseNumber +
            '. A second one was not logged.'
        );
      }
    }
  }

  /**
   * Words a date the same way everywhere.
   * @param value the date
   * @return for example 5 Jan 2027
   */
  public static String formatDate(Date value) {
    return Datetime.newInstance(value, Time.newInstance(12, 0, 0, 0))
      .format('d MMM yyyy');
  }

  /**
   * Words a date for storing and passing back.
   * @param value the date
   * @return the date as yyyy-MM-dd
   */
  public static String toIsoDate(Date value) {
    return Datetime.newInstance(value, Time.newInstance(12, 0, 0, 0))
      .format('yyyy-MM-dd');
  }

  private static String matchType(String ticketType) {
    for (String known : new List<String>{ PROBLEM, ACCESS, INCIDENT }) {
      if (known.equalsIgnoreCase(ticketType?.trim())) {
        return known;
      }
    }
    throw new TicketException('That type of ticket cannot be logged here.');
  }

  /** One line only, so the text cannot add a line such as "Approved: yes". */
  private static String cleanText(String text, Ticket ticket) {
    String line = (text ?? '').replaceAll('\\s+', ' ').trim();
    // An empty value can come back from the agent as the word None.
    if (line.equalsIgnoreCase('none') || line.equalsIgnoreCase('null')) {
      return '';
    }
    String cleaned = IT_SecretFilter.clean(line);
    ticket.secretRemoved =
      ticket.secretRemoved || cleaned.contains(IT_SecretFilter.REMOVED);
    return cleaned.abbreviate(MAX_LENGTH);
  }

  private static void requireText(String text, String message) {
    String meaning = text.replace(IT_SecretFilter.REMOVED, '');
    if (!Pattern.compile('[\\p{L}\\p{N}]').matcher(meaning).find()) {
      throw new TicketException(
        text.contains(IT_SecretFilter.REMOVED)
          ? SECRET_NOTE + ' ' + message
          : message
      );
    }
  }

  private static Date parseNeededBy(String text) {
    Date neededBy = parseDate(text?.trim());
    if (neededBy == null) {
      throw new TicketException('Give a valid date you need access by.');
    }
    if (neededBy < Date.today()) {
      throw new TicketException('The date you need access by is in the past.');
    }
    if (neededBy > Date.today().addDays(MAX_DAYS_AHEAD)) {
      throw new TicketException(
        'The date can be up to ' + MAX_DAYS_AHEAD + ' days ahead.'
      );
    }
    return neededBy;
  }

  /** Date.newInstance turns 30 February into 2 March, so compare the result. */
  private static Date parseDate(String text) {
    if (text == null || !Pattern.matches('\\d{4}-\\d{2}-\\d{2}', text)) {
      return null;
    }
    Date parsed = Date.newInstance(
      Integer.valueOf(text.substring(0, 4)),
      Integer.valueOf(text.substring(5, 7)),
      Integer.valueOf(text.substring(8, 10))
    );
    return toIsoDate(parsed) == text ? parsed : null;
  }
}
