/** Backs Partner_Deal_Registration action get_registrations: target "apex://DR_MyRegistrations". Read-only. */
public with sharing class DR_MyRegistrations {
  private static final Integer MAX_SHOWN = 10;
  @TestVisible
  private static final String NONE_YET = 'Your company has no deal registrations.';
  @TestVisible
  private static final String NOT_FOUND = 'Your company has no deal registration that matches this.';

  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified Contact Id from the session, never from the partner'
    )
    public String contactId;
    @InvocableVariable(
      label='Search'
      description='A reference, customer name or web domain, or all'
    )
    public String search;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Registrations'
      description='Registrations of this partner only, newest first'
    )
    public String registrations = '';
    @InvocableVariable(label='Is Success' description='Whether any were found')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why none are shown. Safe to show the partner.'
    )
    public String errorMessage = '';
  }

  /**
   * Shows partners their own registrations.
   * @param requests Verified contacts and what they look for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='Get My Deal Registrations'
    description='Show the verified partner the status, decision reason and expiry date of its own registrations'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<String> contactIds = new List<String>();
    for (Request request : requests) {
      contactIds.add(request.contactId);
      results.add(new Result());
    }
    try {
      Map<Id, DR_Partners.Partner> partners = DR_Partners.findAll(contactIds);
      Set<Id> accountIds = new Set<Id>();
      for (DR_Partners.Partner partner : partners.values()) {
        accountIds.add(partner.accountId);
      }
      Map<Id, List<DR_Deal_Registration__c>> registrations = DR_Registrations.findByPartner(
        accountIds
      );
      for (Integer i = 0; i < requests.size(); i++) {
        DR_Partners.Partner partner = partners.get(
          DR_Partners.toContactId(contactIds[i])
        );
        if (partner == null) {
          results[i].errorMessage = DR_Partners.NOT_ACTIVE;
        } else {
          show(
            registrations.get(partner.accountId),
            requests[i].search,
            results[i]
          );
        }
      }
    } catch (Exception problem) {
      DR_Rules.logProblem('DR_MyRegistrations', problem);
      for (Result result : results) {
        result.registrations = '';
        result.isSuccess = false;
        result.errorMessage = DR_Rules.UNAVAILABLE;
      }
    }
    return results;
  }

  private static void show(
    List<DR_Deal_Registration__c> own,
    String search,
    Result result
  ) {
    List<String> shown = new List<String>();
    Integer matches = 0;
    for (DR_Deal_Registration__c item : own) {
      if (isMatch(item, DR_Rules.tidy(search))) {
        matches++;
        if (matches <= MAX_SHOWN) {
          shown.add(DR_Registrations.describe(item));
        }
      }
    }
    result.isSuccess = matches > 0;
    if (matches == 0) {
      result.errorMessage = own.isEmpty() ? NONE_YET : NOT_FOUND;
      return;
    }
    result.registrations =
      'Showing ' +
      shown.size() +
      ' of ' +
      matches +
      ', newest first:\n\n' +
      String.join(shown, '\n\n');
  }

  private static Boolean isMatch(DR_Deal_Registration__c item, String search) {
    if (search == '' || search.equalsIgnoreCase('all')) {
      return true;
    }
    if (item.Name.equalsIgnoreCase(search)) {
      return true;
    }
    if (search.isNumeric()) {
      return item.Name.removeStart('DR-').replaceFirst('^0+', '') ==
        search.replaceFirst('^0+', '');
    }
    String key = DR_Deal.toKey(search);
    return DR_Domains.areRelated(
        item.Customer_Domain__c,
        DR_Domains.strip(search)
      ) || (key != '' && DR_Deal.toKey(item.Customer_Name__c).contains(key));
  }
}
