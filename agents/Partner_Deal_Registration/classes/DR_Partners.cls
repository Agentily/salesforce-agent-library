/**
 * Finds the partner company of a verified contact, as the agent user. Every
 * action calls this again, so clearing the partner flag works at once.
 */
public with sharing class DR_Partners {
  public static final String NOT_ACTIVE = 'Your company is not set up as an active partner for deal registration. The channel team can help with this.';

  /** An active partner company and the contact who is asking. */
  public class Partner {
    public Id contactId;
    public Id accountId;
    public String name;
  }

  /**
   * Finds the active partners behind contacts.
   * @param contactIds Contact Ids from the verified session. Other values are ignored.
   * @return Partners by contact Id. Contacts of other companies are left out.
   */
  public static Map<Id, Partner> findAll(List<String> contactIds) {
    Set<Id> validIds = new Set<Id>();
    for (String contactId : contactIds) {
      if (toContactId(contactId) != null) {
        validIds.add(toContactId(contactId));
      }
    }
    Map<Id, Partner> partners = new Map<Id, Partner>();
    if (validIds.isEmpty()) {
      return partners;
    }
    for (Contact person : [
      SELECT Id, AccountId, Account.Name
      FROM Contact
      WHERE Id IN :validIds AND Account.DR_Active_Partner__c = TRUE
      WITH USER_MODE
    ]) {
      Partner found = new Partner();
      found.contactId = person.Id;
      found.accountId = person.AccountId;
      found.name = DR_Rules.tidy(person.Account.Name);
      partners.put(person.Id, found);
    }
    return partners;
  }

  /**
   * Finds the active partner behind one contact.
   * @param contactId Contact Id from the verified session
   * @return The partner. Refuses if there is none.
   */
  public static Partner find(String contactId) {
    Partner found = findAll(new List<String>{ contactId })
      .get(toContactId(contactId));
    if (found == null) {
      throw new DR_Rules.RefusalException(NOT_ACTIVE);
    }
    return found;
  }

  /**
   * Checks an Id that arrives as text.
   * @param value Any text
   * @return The Id, or null if it is not the Id of a contact
   */
  public static Id toContactId(String value) {
    if (
      value instanceof Id &&
      ((Id) value).getSobjectType() == Contact.SObjectType
    ) {
      return (Id) value;
    }
    return null;
  }
}
