/** Counts the conflict checks of a partner, so that nobody can test a long list of companies. */
public with sharing class DR_CheckLimit {
  @TestVisible
  private static final String REACHED = 'Your company has reached the number of customer checks allowed for today. Please try again tomorrow, or ask for a person.';

  /**
   * Records a check, or refuses it. Checking the same customer again on the same
   * day does not count twice. Lock the partner before calling this.
   * @param partner Partner that asks
   * @param deal Deal to check
   */
  public static void register(DR_Partners.Partner partner, DR_Deal deal) {
    Date today = Date.today();
    List<DR_Deal_Check__c> earlierChecks = [
      SELECT Customer_Domain__c, Customer_Key__c
      FROM DR_Deal_Check__c
      WHERE Partner_Account__c = :partner.accountId AND Checked_On__c = :today
      WITH USER_MODE
      LIMIT 10000
    ];
    for (DR_Deal_Check__c earlier : earlierChecks) {
      if (
        earlier.Customer_Domain__c == deal.customerDomain &&
        earlier.Customer_Key__c == deal.customerKey
      ) {
        return;
      }
    }
    if (earlierChecks.size() >= DR_Rules.getMaxChecksPerDay()) {
      throw new DR_Rules.RefusalException(REACHED);
    }
    Database.insert(
      new DR_Deal_Check__c(
        Partner_Account__c = partner.accountId,
        Partner_Contact__c = partner.contactId,
        Checked_On__c = today,
        Customer_Domain__c = deal.customerDomain,
        Customer_Key__c = deal.customerKey
      ),
      AccessLevel.USER_MODE
    );
  }
}
