/**
 * Reads the tickets of the running user, and nothing else.
 *
 * Runs without sharing on purpose. Once a ticket belongs to an IT queue, its
 * creator usually can no longer open it, but should still see its status. Every
 * query therefore filters on CreatedById, which nobody can choose, and on the IT
 * ticket type. There is no way to pass in another user. Never remove the filters.
 */
public without sharing class IT_OwnTickets {
  private static final Integer MAX_TICKETS = 200;

  /**
   * Gets the newest tickets of the running user.
   * @return up to 200 tickets, newest first; empty without access to cases
   */
  public static List<Case> getRecent() {
    if (!canReadCases()) {
      return new List<Case>();
    }
    return [
      SELECT
        CaseNumber,
        Subject,
        Status,
        IsClosed,
        CreatedDate,
        OwnerId,
        IT_Ticket_Type__c,
        (
          SELECT CommentBody, CreatedDate
          FROM CaseComments
          WHERE IsPublished = TRUE
          ORDER BY CreatedDate DESC
          LIMIT 1
        )
      FROM Case
      WHERE CreatedById = :UserInfo.getUserId() AND IT_Ticket_Type__c != NULL
      WITH SYSTEM_MODE
      ORDER BY CreatedDate DESC, CaseNumber DESC
      LIMIT :MAX_TICKETS
    ];
  }

  /**
   * Gets tickets of the running user by number.
   * @param ticketNumbers case numbers to look for
   * @return the matching tickets that this user created
   */
  public static List<Case> getByNumber(Set<String> ticketNumbers) {
    if (ticketNumbers.isEmpty() || !canReadCases()) {
      return new List<Case>();
    }
    return [
      SELECT
        CaseNumber,
        Subject,
        Status,
        IsClosed,
        CreatedDate,
        OwnerId,
        IT_Ticket_Type__c,
        (
          SELECT CommentBody, CreatedDate
          FROM CaseComments
          WHERE IsPublished = TRUE
          ORDER BY CreatedDate DESC
          LIMIT 1
        )
      FROM Case
      WHERE
        CaseNumber IN :ticketNumbers
        AND CreatedById = :UserInfo.getUserId()
        AND IT_Ticket_Type__c != NULL
      WITH SYSTEM_MODE
      LIMIT 1000
    ];
  }

  /**
   * Gets the number and owner of tickets this user has just logged.
   * @param ticketIds Ids of the new cases
   * @return the tickets by Id
   */
  public static Map<Id, Case> getLogged(Set<Id> ticketIds) {
    return new Map<Id, Case>(
      [
        SELECT CaseNumber, OwnerId
        FROM Case
        WHERE Id IN :ticketIds AND CreatedById = :UserInfo.getUserId()
        WITH SYSTEM_MODE
        LIMIT 1000
      ]
    );
  }

  /**
   * Checks object access, which system mode queries do not.
   * @return whether the running user may read cases at all
   */
  public static Boolean canReadCases() {
    return Schema.SObjectType.Case.isAccessible();
  }
}
