/**
 * Reads contacts and open leads, with their contact preferences, as far as the
 * signed-in user may see them.
 */
public with sharing class PR_PersonSelector {
  private static final Integer MAX_ROWS = 1000;

  /** A contact or an open lead. */
  public class Person {
    /** Id of the contact or lead. */
    public Id recordId;
    /** "contact" or "lead". */
    public String kind;
    public String name;
    public String firstName;
    public String title;
    public String company;
    public String industry;
    public String email;
    public String phone;
    /** Account of a contact. Null for a lead. */
    public Id accountId;
    public Date createdOn;
    /** Null when the user may not read the preference. */
    public Boolean isEmailOptOut;
    /** Null when the user may not read the preference. */
    public Boolean isDoNotCall;

    /**
     * Describes opt-outs, and preferences that could not be read.
     * @return What the user must know before contacting this person. Blank when
     * there is nothing
     */
    public String describePreferences() {
      List<String> notes = new List<String>();
      if (isEmailOptOut == true) {
        notes.add('Opted out of email: do not email.');
      }
      if (isDoNotCall == true) {
        notes.add('Marked Do Not Call: do not phone.');
      }
      if (isEmailOptOut == null || isDoNotCall == null) {
        notes.add('Contact preferences could not be read with your access.');
      }
      return String.join(notes, ' ');
    }

    /**
     * Describes the person for a list of choices.
     * @return Name, title, company, type and Id on one line
     */
    public String describe() {
      return PR_TextUtil.joinFilled(new List<String>{ name, title, company }) +
        ' (' +
        kind +
        ', Id ' +
        recordId +
        ')';
    }
  }

  /**
   * Reads people by Id.
   * @param recordIds Contact and lead Ids. Other Ids are ignored
   * @return The people found, by Id. Converted leads are left out
   * @throws QueryException If the user may not read contacts or leads
   */
  public static Map<Id, Person> getPeopleById(Set<Id> recordIds) {
    Map<Id, Person> peopleById = new Map<Id, Person>();
    Set<Id> contactIds = filterByType(recordIds, Contact.SObjectType);
    Set<Id> leadIds = filterByType(recordIds, Lead.SObjectType);
    if (!contactIds.isEmpty()) {
      addContacts(
        peopleById,
        [
          SELECT
            Name,
            FirstName,
            Title,
            Email,
            Phone,
            AccountId,
            Account.Name,
            Account.Industry,
            CreatedDate
          FROM Contact
          WHERE Id IN :contactIds
          WITH USER_MODE
        ]
      );
    }
    if (!leadIds.isEmpty()) {
      addLeads(
        peopleById,
        [
          SELECT
            Name,
            FirstName,
            Title,
            Email,
            Phone,
            Company,
            Industry,
            CreatedDate
          FROM Lead
          WHERE Id IN :leadIds AND IsConverted = FALSE
          WITH USER_MODE
        ]
      );
    }
    addPreferences(peopleById);
    return peopleById;
  }

  /**
   * Reads the people of some accounts.
   * @param accountIds Accounts to list the people of
   * @return Contacts of those accounts, by Id, newest first
   * @throws QueryException If the user may not read contacts
   */
  public static Map<Id, Person> getPeopleByAccount(Set<Id> accountIds) {
    Map<Id, Person> peopleById = new Map<Id, Person>();
    addContacts(
      peopleById,
      [
        SELECT
          Name,
          FirstName,
          Title,
          Email,
          Phone,
          AccountId,
          Account.Name,
          Account.Industry,
          CreatedDate
        FROM Contact
        WHERE AccountId IN :accountIds
        WITH USER_MODE
        ORDER BY CreatedDate DESC
        LIMIT :MAX_ROWS
      ]
    );
    addPreferences(peopleById);
    return peopleById;
  }

  private static Set<Id> filterByType(Set<Id> recordIds, SObjectType type) {
    Set<Id> matchingIds = new Set<Id>();
    for (Id recordId : recordIds) {
      if (recordId?.getSobjectType() == type) {
        matchingIds.add(recordId);
      }
    }
    return matchingIds;
  }

  private static void addContacts(
    Map<Id, Person> peopleById,
    List<Contact> contacts
  ) {
    for (Contact record : contacts) {
      Person person = new Person();
      person.recordId = record.Id;
      person.kind = 'contact';
      person.name = PR_TextUtil.toLine(record.Name);
      person.firstName = PR_TextUtil.toLine(record.FirstName);
      person.title = PR_TextUtil.toLine(record.Title);
      person.company = PR_TextUtil.toLine(record.Account?.Name);
      person.industry = PR_TextUtil.toLine(record.Account?.Industry);
      person.email = record.Email;
      person.phone = record.Phone;
      person.accountId = record.AccountId;
      person.createdOn = record.CreatedDate.date();
      peopleById.put(record.Id, person);
    }
  }

  private static void addLeads(Map<Id, Person> peopleById, List<Lead> leads) {
    for (Lead record : leads) {
      Person person = new Person();
      person.recordId = record.Id;
      person.kind = 'lead';
      person.name = PR_TextUtil.toLine(record.Name);
      person.firstName = PR_TextUtil.toLine(record.FirstName);
      person.title = PR_TextUtil.toLine(record.Title);
      person.company = PR_TextUtil.toLine(record.Company);
      person.industry = PR_TextUtil.toLine(record.Industry);
      person.email = record.Email;
      person.phone = record.Phone;
      person.createdOn = record.CreatedDate.date();
      peopleById.put(record.Id, person);
    }
  }

  /**
   * Preferences are read separately. Without access they stay null, and
   * PR_OutreachRules then refuses email instead of guessing.
   */
  private static void addPreferences(Map<Id, Person> peopleById) {
    Set<Id> contactIds = filterByType(peopleById.keySet(), Contact.SObjectType);
    Set<Id> leadIds = filterByType(peopleById.keySet(), Lead.SObjectType);
    List<SObject> records = new List<SObject>();
    try {
      if (!contactIds.isEmpty()) {
        records.addAll(
          (List<SObject>) [
            SELECT HasOptedOutOfEmail, DoNotCall
            FROM Contact
            WHERE Id IN :contactIds
            WITH USER_MODE
          ]
        );
      }
      if (!leadIds.isEmpty()) {
        records.addAll(
          (List<SObject>) [
            SELECT HasOptedOutOfEmail, DoNotCall
            FROM Lead
            WHERE Id IN :leadIds
            WITH USER_MODE
          ]
        );
      }
    } catch (QueryException noAccess) {
      records.clear();
    }
    for (SObject record : records) {
      Person person = peopleById.get(record.Id);
      person.isEmailOptOut = (Boolean) record.get('HasOptedOutOfEmail');
      person.isDoNotCall = (Boolean) record.get('DoNotCall');
    }
  }
}
