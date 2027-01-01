/**
 * Reads everything a brief is built from, as far as the signed-in user may see
 * it. A part that cannot be read is listed in unreadableParts, so the brief can
 * say so instead of reporting it as empty.
 */
public with sharing class PR_BriefSelector {
  private static final Integer MAX_ROWS = 2000;

  /** A Task or Event, reduced to what the brief shows. */
  public class ActivityItem {
    public String kind;
    public String subject;
    public String personName;
    public Date day;
    /** True for a closed task or a past event. */
    public Boolean isDone;
  }

  /** The records behind one or more briefs, grouped by the record they are for. */
  public class BriefData {
    public Map<Id, Account> accountsById = new Map<Id, Account>();
    /** Accounts whose profile fields could be read. */
    public Map<Id, Account> profilesById = new Map<Id, Account>();
    public Map<Id, Lead> leadsById = new Map<Id, Lead>();
    public Map<Id, PR_PersonSelector.Person> peopleById = new Map<Id, PR_PersonSelector.Person>();
    public Map<Id, List<PR_PersonSelector.Person>> peopleByAccountId = new Map<Id, List<PR_PersonSelector.Person>>();
    public Map<Id, List<Opportunity>> opportunitiesByAccountId = new Map<Id, List<Opportunity>>();
    /** Keyed by account Id, or by lead or contact Id when there is no account. */
    public Map<Id, List<ActivityItem>> activitiesByOwnerId = new Map<Id, List<ActivityItem>>();
    /** Keyed like activitiesByOwnerId. */
    public Map<Id, List<Case>> casesByOwnerId = new Map<Id, List<Case>>();
    public Set<String> unreadableParts = new Set<String>();
  }

  /**
   * Reads the records behind some briefs.
   * @param recordIds Accounts, contacts and leads to brief on
   * @return Their data. Records the user cannot see are left out
   */
  public static BriefData getData(Set<Id> recordIds) {
    BriefData data = new BriefData();
    try {
      data.peopleById = PR_PersonSelector.getPeopleById(recordIds);
    } catch (QueryException noAccess) {
      data.unreadableParts.add('people');
    }
    Set<Id> accountIds = new Set<Id>(recordIds);
    for (PR_PersonSelector.Person person : data.peopleById.values()) {
      accountIds.add(person.accountId);
    }
    accountIds.remove(null);
    addAccounts(data, accountIds);
    accountIds = data.accountsById.keySet();
    addLeads(data);
    addPeople(data, accountIds);
    addOpportunities(data, accountIds);
    addTasks(data, accountIds);
    addEvents(data, accountIds);
    addOpenCases(data, accountIds);
    return data;
  }

  private static void addAccounts(BriefData data, Set<Id> accountIds) {
    try {
      data.accountsById.putAll(
        [SELECT Name FROM Account WHERE Id IN :accountIds WITH USER_MODE]
      );
      data.profilesById.putAll(
        [
          SELECT
            Name,
            Industry,
            Type,
            Website,
            NumberOfEmployees,
            FORMAT(AnnualRevenue) formattedRevenue,
            BillingCity,
            BillingCountry,
            Description,
            Owner.Name
          FROM Account
          WHERE Id IN :accountIds
          WITH USER_MODE
        ]
      );
    } catch (QueryException noAccess) {
      data.unreadableParts.add('company profile');
    }
  }

  private static void addLeads(BriefData data) {
    try {
      data.leadsById.putAll(
        [
          SELECT
            Status,
            LeadSource,
            Industry,
            Website,
            NumberOfEmployees,
            City,
            Country,
            Description,
            Owner.Name
          FROM Lead
          WHERE Id IN :data.peopleById.keySet()
          WITH USER_MODE
        ]
      );
    } catch (QueryException noAccess) {
      data.unreadableParts.add('lead details');
    }
  }

  private static void addPeople(BriefData data, Set<Id> accountIds) {
    try {
      for (
        PR_PersonSelector.Person person : PR_PersonSelector.getPeopleByAccount(
            accountIds
          )
          .values()
      ) {
        if (!data.peopleByAccountId.containsKey(person.accountId)) {
          data.peopleByAccountId.put(
            person.accountId,
            new List<PR_PersonSelector.Person>()
          );
        }
        data.peopleByAccountId.get(person.accountId).add(person);
      }
    } catch (QueryException noAccess) {
      data.unreadableParts.add('key people');
    }
  }

  private static void addOpportunities(BriefData data, Set<Id> accountIds) {
    try {
      for (Opportunity deal : [
        SELECT
          Name,
          AccountId,
          StageName,
          FORMAT(Amount) formattedAmount,
          CloseDate,
          IsClosed,
          IsWon
        FROM Opportunity
        WHERE AccountId IN :accountIds
        WITH USER_MODE
        ORDER BY CloseDate DESC, Id
        LIMIT :MAX_ROWS
      ]) {
        if (!data.opportunitiesByAccountId.containsKey(deal.AccountId)) {
          data.opportunitiesByAccountId.put(
            deal.AccountId,
            new List<Opportunity>()
          );
        }
        data.opportunitiesByAccountId.get(deal.AccountId).add(deal);
      }
    } catch (QueryException noAccess) {
      data.unreadableParts.add('deals');
    }
  }

  private static void addTasks(BriefData data, Set<Id> accountIds) {
    try {
      for (Task record : [
        SELECT
          Subject,
          ActivityDate,
          CreatedDate,
          IsClosed,
          WhoId,
          Who.Name,
          AccountId
        FROM Task
        WHERE AccountId IN :accountIds OR WhoId IN :data.peopleById.keySet()
        WITH USER_MODE
        ORDER BY CreatedDate DESC
        LIMIT :MAX_ROWS
      ]) {
        ActivityItem item = new ActivityItem();
        item.kind = 'task';
        item.subject = PR_TextUtil.toLine(record.Subject);
        item.personName = PR_TextUtil.toLine(record.Who?.Name);
        item.day = record.ActivityDate;
        item.isDone = record.IsClosed;
        if (item.isDone && item.day == null) {
          item.day = record.CreatedDate.date();
        }
        addActivity(
          data,
          getOwnerId(data, record.AccountId, record.WhoId),
          item
        );
      }
    } catch (QueryException noAccess) {
      data.unreadableParts.add('tasks');
    }
  }

  private static void addEvents(BriefData data, Set<Id> accountIds) {
    try {
      for (Event record : [
        SELECT
          Subject,
          StartDateTime,
          EndDateTime,
          ActivityDate,
          WhoId,
          Who.Name,
          AccountId
        FROM Event
        WHERE AccountId IN :accountIds OR WhoId IN :data.peopleById.keySet()
        WITH USER_MODE
        ORDER BY ActivityDate DESC
        LIMIT :MAX_ROWS
      ]) {
        ActivityItem item = new ActivityItem();
        item.kind = 'event';
        item.subject = PR_TextUtil.toLine(record.Subject);
        item.personName = PR_TextUtil.toLine(record.Who?.Name);
        item.day = record.ActivityDate;
        item.isDone = record.EndDateTime == null
          ? record.ActivityDate < Date.today()
          : record.EndDateTime < Datetime.now();
        addActivity(
          data,
          getOwnerId(data, record.AccountId, record.WhoId),
          item
        );
      }
    } catch (QueryException noAccess) {
      data.unreadableParts.add('events');
    }
  }

  /**
   * The account being briefed on. If the activity or case is filed under another
   * account, the account of the person, or else the person.
   */
  private static Id getOwnerId(BriefData data, Id accountId, Id personId) {
    return data.accountsById.containsKey(accountId)
      ? accountId
      : data.peopleById.get(personId)?.accountId ?? personId;
  }

  private static void addActivity(
    BriefData data,
    Id ownerId,
    ActivityItem item
  ) {
    if (!data.activitiesByOwnerId.containsKey(ownerId)) {
      data.activitiesByOwnerId.put(ownerId, new List<ActivityItem>());
    }
    data.activitiesByOwnerId.get(ownerId).add(item);
  }

  private static void addOpenCases(BriefData data, Set<Id> accountIds) {
    try {
      for (Case openCase : [
        SELECT
          CaseNumber,
          Subject,
          Status,
          Priority,
          CreatedDate,
          AccountId,
          ContactId
        FROM Case
        WHERE
          IsClosed = FALSE
          AND (AccountId IN :accountIds
          OR ContactId IN :data.peopleById.keySet())
        WITH USER_MODE
        ORDER BY CreatedDate DESC
        LIMIT :MAX_ROWS
      ]) {
        Id ownerId = getOwnerId(data, openCase.AccountId, openCase.ContactId);
        if (!data.casesByOwnerId.containsKey(ownerId)) {
          data.casesByOwnerId.put(ownerId, new List<Case>());
        }
        data.casesByOwnerId.get(ownerId).add(openCase);
      }
    } catch (QueryException noAccess) {
      data.unreadableParts.add('support cases');
    }
  }
}
