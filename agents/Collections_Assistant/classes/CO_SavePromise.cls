/**
 * Backs Collections_Assistant action save_promise: target "apex://CO_SavePromise".
 * Logs a confirmed promise to pay. Checks every rule again, and saves only what
 * the user agreed to. Never changes an invoice or records a payment.
 */
public with sharing class CO_SavePromise {
  private static final String NOT_SAVED = 'The promise was not logged. ';

  /** One confirmed promise. */
  public class Request {
    @InvocableVariable(
      label='Account Id'
      description='Account Id returned by CO_CheckPromise'
      required=true
    )
    public String accountId;
    @InvocableVariable(
      label='Amount'
      description='The amount the user confirmed'
      required=true
    )
    public String amount;
    @InvocableVariable(
      label='Currency Code'
      description='Currency returned by CO_CheckPromise'
      required=true
    )
    public String currencyCode;
    @InvocableVariable(
      label='Promise Date'
      description='The date the user confirmed, yyyy-MM-dd'
      required=true
    )
    public String promiseDate;
    @InvocableVariable(
      label='Confirmed Summary'
      description='The exact text the user agreed to, from CO_CheckPromise'
      required=true
    )
    public String confirmedSummary;
  }

  /** What happened. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What happened, to repeat to the user'
    )
    public String message = '';
    @InvocableVariable(
      label='Promise Id'
      description='Id of the promise record'
    )
    public String promiseId = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the promise was logged'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the promise was not logged'
    )
    public String errorMessage = '';
  }

  /**
   * Logs confirmed promises.
   * @param requests The confirmed promises
   * @return One result for each request
   */
  @InvocableMethod(
    label='CO Save Promise'
    description='Log a confirmed promise to pay on an account'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<CO_PromiseChecker.Order> orders = new List<CO_PromiseChecker.Order>();
    List<String> references = new List<String>();
    for (Request request : requests) {
      results.add(new Result());
      CO_PromiseChecker.Order item = new CO_PromiseChecker.Order();
      item.accountRef = request.accountId;
      item.amount = request.amount;
      item.currencyCode = request.currencyCode;
      item.promiseDate = request.promiseDate;
      orders.add(item);
      references.add(request.accountId);
    }
    try {
      Set<Id> accountIds = new Set<Id>();
      for (CO_AccountFinder.Match match : CO_AccountFinder.find(references)) {
        if (match.record != null) {
          accountIds.add(match.record.Id);
        }
      }
      CO_SafetyChecks.lockAccounts(accountIds);
      saveAll(requests, CO_PromiseChecker.check(orders), results);
    } catch (CO_Rules.CollectionsException e) {
      failAll(results, NOT_SAVED + e.getMessage());
    } catch (QueryException e) {
      failAll(results, NOT_SAVED + CO_Rules.UNAVAILABLE);
    }
    return results;
  }

  private static void saveAll(
    List<Request> requests,
    List<CO_PromiseChecker.Proposal> proposals,
    List<Result> results
  ) {
    List<CO_Promise__c> records = new List<CO_Promise__c>();
    List<Integer> positions = new List<Integer>();
    Set<String> usedKeys = new Set<String>();
    for (Integer i = 0; i < proposals.size(); i++) {
      CO_PromiseChecker.Proposal proposal = proposals[i];
      if (proposal.errorMessage != '') {
        results[i].errorMessage = NOT_SAVED + proposal.errorMessage;
      } else if (proposal.summary != requests[i].confirmedSummary) {
        results[i].errorMessage =
          NOT_SAVED +
          'The balance has changed since you confirmed. Please check the details again.';
      } else if (!usedKeys.add(proposal.accountId + proposal.currencyCode)) {
        results[i].errorMessage =
          NOT_SAVED + 'A promise for this account is already being logged.';
      } else {
        records.add(
          new CO_Promise__c(
            Account__c = proposal.accountId,
            Amount__c = proposal.amount,
            Currency_Code__c = proposal.currencyCode,
            Promise_Date__c = proposal.promiseDate,
            Open_Balance_Before__c = proposal.openBalance,
            Status__c = 'Open'
          )
        );
        positions.add(i);
      }
    }
    List<Database.SaveResult> saved = Database.insert(
      records,
      false,
      AccessLevel.USER_MODE
    );
    Map<Id, CO_Promise__c> savedById = new Map<Id, CO_Promise__c>(
      [SELECT Id, Name FROM CO_Promise__c WHERE Id IN :records WITH USER_MODE]
    );
    for (Integer i = 0; i < saved.size(); i++) {
      Result result = results[positions[i]];
      result.isSuccess = saved[i].isSuccess();
      if (result.isSuccess) {
        result.promiseId = saved[i].getId();
        result.message =
          'Logged as ' +
          savedById.get(saved[i].getId())?.Name +
          ': ' +
          CO_Rules.formatMoney(
            records[i].Amount__c,
            records[i].Currency_Code__c
          ) +
          ' by ' +
          CO_Rules.formatDay(records[i].Promise_Date__c) +
          ' for ' +
          proposals[positions[i]].accountName +
          '. This records what the customer said, not a payment.';
      } else {
        result.errorMessage =
          NOT_SAVED + 'Salesforce did not accept the record.';
      }
    }
  }

  private static void failAll(List<Result> results, String errorMessage) {
    for (Result result : results) {
      result.isSuccess = false;
      result.errorMessage = errorMessage;
    }
  }
}
