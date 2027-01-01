/**
 * Backs Collections_Assistant action explain_account: target "apex://CO_ExplainAccount".
 * One account in detail: overdue invoices, ageing, disputes, promises and the
 * last contact on record. Read-only.
 */
public with sharing class CO_ExplainAccount {
  private static final Integer LISTED = 20;
  private static final Integer MAX_ACTIVITIES = 2000;
  private static final List<String> AGE_GROUPS = new List<String>{
    '1 to 30 days',
    '31 to 60 days',
    '61 to 90 days',
    'over 90 days'
  };

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Account'
      description='Account name or record Id'
      required=true
    )
    public String accountRef;
  }

  /** The explanation, ready to show. */
  public class Result {
    @InvocableVariable(
      label='Account Detail'
      description='Overdue invoices, ageing, disputes, promises and last contact'
    )
    public String accountDetail = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether one account was found and read'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why there is no detail'
    )
    public String errorMessage = '';
  }

  /**
   * Explains accounts.
   * @param requests The accounts to explain
   * @return One explanation for each request
   */
  @InvocableMethod(
    label='CO Explain Account'
    description='Explain what one account owes: overdue invoices, ageing by currency, open disputes, promises and last contact (read-only)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<String> references = new List<String>();
    for (Request request : requests) {
      results.add(new Result());
      references.add(request.accountRef);
    }
    try {
      explain(CO_AccountFinder.find(references), results);
    } catch (QueryException e) {
      for (Result result : results) {
        result.isSuccess = false;
        result.accountDetail = '';
        result.errorMessage = CO_Rules.UNAVAILABLE;
      }
    }
    return results;
  }

  private static void explain(
    List<CO_AccountFinder.Match> matches,
    List<Result> results
  ) {
    Set<Id> accountIds = new Set<Id>();
    for (CO_AccountFinder.Match match : matches) {
      if (match.record != null) {
        accountIds.add(match.record.Id);
      }
    }
    CO_Ledger.Book book = CO_Ledger.load(accountIds);
    Map<Id, String> disputeTextByInvoiceId = getDisputeTexts(book);
    Map<Id, String> lastContactByAccountId = getLastContacts(accountIds);
    for (Integer i = 0; i < matches.size(); i++) {
      Account record = matches[i].record;
      if (record == null) {
        results[i].errorMessage = matches[i].errorMessage;
        continue;
      }
      CO_Position position = book.positionsByAccountId.get(record.Id) ??
        new CO_Position(record.Id, record.Name);
      List<String> lines = new List<String>{
        'Account: ' + record.Name,
        'Today: ' + CO_Rules.formatDay(Date.today())
      };
      lines.addAll(describeOverdue(position));
      lines.addAll(describeDisputes(position, disputeTextByInvoiceId));
      lines.addAll(describePromises(position));
      lines.add(
        'Last contact on record: ' +
        (lastContactByAccountId.get(record.Id) ??
          'none among completed tasks and past meetings you can see')
      );
      if (book.isTruncated) {
        lines.add('Warning: too many open invoices to read them all.');
      }
      results[i].accountDetail = String.join(lines, '\n');
      results[i].isSuccess = true;
    }
  }

  private static List<String> describeOverdue(CO_Position position) {
    List<CO_Position.Invoice> collectable = position.getCollectable();
    List<String> lines = new List<String>{
      'Overdue, not disputed: ' +
      CO_Rules.formatTotals(CO_Position.sumByCurrency(collectable))
    };
    if (!collectable.isEmpty()) {
      CO_Rules.Score score = CO_Rules.getScore(position, CO_Rules.getBands());
      lines.add('Priority: ' + score.points + ' (' + score.reasons + ')');
      lines.add('Ageing, not disputed:');
      lines.addAll(describeAgeing(collectable));
      lines.add('Overdue invoices, oldest first:');
    }
    for (Integer i = 0; i < Math.min(LISTED, collectable.size()); i++) {
      lines.add('- ' + describeInvoice(collectable[i]));
    }
    if (collectable.size() > LISTED) {
      lines.add('- and ' + (collectable.size() - LISTED) + ' more');
    }
    List<CO_Position.Invoice> notOverdue = new List<CO_Position.Invoice>();
    for (CO_Position.Invoice item : position.invoices) {
      if (!item.isDisputed && item.getDaysOverdue() == 0) {
        notOverdue.add(item);
      }
    }
    lines.add(
      'Open but not overdue, not disputed: ' +
      CO_Rules.formatTotals(CO_Position.sumByCurrency(notOverdue))
    );
    return lines;
  }

  private static List<String> describeAgeing(
    List<CO_Position.Invoice> collectable
  ) {
    List<List<CO_Position.Invoice>> itemsByGroup = new List<List<CO_Position.Invoice>>();
    for (Integer i = 0; i < AGE_GROUPS.size(); i++) {
      itemsByGroup.add(new List<CO_Position.Invoice>());
    }
    for (CO_Position.Invoice item : collectable) {
      itemsByGroup[CO_Rules.getAgeGroup(item.getDaysOverdue())].add(item);
    }
    List<String> lines = new List<String>();
    for (Integer i = 0; i < AGE_GROUPS.size(); i++) {
      lines.add(
        '- ' +
          AGE_GROUPS[i] +
          ': ' +
          CO_Rules.formatTotals(CO_Position.sumByCurrency(itemsByGroup[i]))
      );
    }
    return lines;
  }

  private static String describeInvoice(CO_Position.Invoice item) {
    Integer days = item.getDaysOverdue();
    return item.invoiceNumber +
      ', due ' +
      CO_Rules.formatDay(item.dueDate) +
      (days == 0
        ? ''
        : ', ' + days + (days == 1 ? ' day' : ' days') + ' overdue') +
      ', ' +
      CO_Rules.formatMoney(item.balance, item.currencyCode);
  }

  private static List<String> describeDisputes(
    CO_Position position,
    Map<Id, String> disputeTextByInvoiceId
  ) {
    List<CO_Position.Invoice> disputed = position.getDisputed();
    if (disputed.isEmpty()) {
      return new List<String>{ 'Open disputes: none' };
    }
    List<String> lines = new List<String>{
      'Open disputes, left out of the amounts above and of reminders:'
    };
    for (Integer i = 0; i < Math.min(LISTED, disputed.size()); i++) {
      lines.add(
        '- ' +
          describeInvoice(disputed[i]) +
          ', ' +
          (disputeTextByInvoiceId.get(disputed[i].invoiceId) ??
            'case not visible to you')
      );
    }
    if (disputed.size() > LISTED) {
      lines.add('- and ' + (disputed.size() - LISTED) + ' more');
    }
    return lines;
  }

  private static List<String> describePromises(CO_Position position) {
    if (position.promises.isEmpty()) {
      return new List<String>{ 'Open promises: none' };
    }
    List<String> lines = new List<String>{ 'Open promises:' };
    for (Integer i = 0; i < Math.min(LISTED, position.promises.size()); i++) {
      lines.add(
        '- ' + CO_ListPromises.describe(position, position.promises[i])
      );
    }
    if (position.promises.size() > LISTED) {
      lines.add('- and ' + (position.promises.size() - LISTED) + ' more');
    }
    return lines;
  }

  // Case number and status of each dispute, for cases the user can see.
  private static Map<Id, String> getDisputeTexts(CO_Ledger.Book book) {
    Set<Id> invoiceIds = new Set<Id>();
    for (CO_Position position : book.positionsByAccountId.values()) {
      for (CO_Position.Invoice item : position.getDisputed()) {
        invoiceIds.add(item.invoiceId);
      }
    }
    Map<Id, String> textByInvoiceId = new Map<Id, String>();
    if (invoiceIds.isEmpty()) {
      return textByInvoiceId;
    }
    for (Case dispute : [
      SELECT CaseNumber, Status, BL_Invoice__c
      FROM Case
      WHERE BL_Invoice__c IN :invoiceIds AND IsClosed = FALSE
      WITH USER_MODE
      ORDER BY CreatedDate ASC
      LIMIT :MAX_ACTIVITIES
    ]) {
      textByInvoiceId.put(
        dispute.BL_Invoice__c,
        'case ' + dispute.CaseNumber + ' (' + dispute.Status + ')'
      );
    }
    return textByInvoiceId;
  }

  // The newest completed task or past meeting of each account.
  private static Map<Id, String> getLastContacts(Set<Id> accountIds) {
    Map<Id, Datetime> timeByAccountId = new Map<Id, Datetime>();
    Map<Id, String> textByAccountId = new Map<Id, String>();
    if (accountIds.isEmpty()) {
      return textByAccountId;
    }
    for (Task item : [
      SELECT AccountId, Subject, CompletedDateTime
      FROM Task
      WHERE
        AccountId IN :accountIds
        AND IsClosed = TRUE
        AND CompletedDateTime != NULL
      WITH USER_MODE
      ORDER BY CompletedDateTime DESC
      LIMIT :MAX_ACTIVITIES
    ]) {
      if (!timeByAccountId.containsKey(item.AccountId)) {
        timeByAccountId.put(item.AccountId, item.CompletedDateTime);
        textByAccountId.put(
          item.AccountId,
          describeContact('task', item.CompletedDateTime, item.Subject)
        );
      }
    }
    for (Event item : [
      SELECT AccountId, Subject, StartDateTime
      FROM Event
      WHERE AccountId IN :accountIds AND StartDateTime <= :Datetime.now()
      WITH USER_MODE
      ORDER BY StartDateTime DESC
      LIMIT :MAX_ACTIVITIES
    ]) {
      Datetime latest = timeByAccountId.get(item.AccountId);
      if (latest == null || item.StartDateTime > latest) {
        timeByAccountId.put(item.AccountId, item.StartDateTime);
        textByAccountId.put(
          item.AccountId,
          describeContact('meeting', item.StartDateTime, item.Subject)
        );
      }
    }
    return textByAccountId;
  }

  private static String describeContact(
    String kind,
    Datetime contactedOn,
    String subject
  ) {
    return CO_Rules.formatDay(contactedOn.date()) +
      ', ' +
      kind +
      ' "' +
      (subject ?? 'no subject').normalizeSpace().abbreviate(100) +
      '"';
  }
}
