/**
 * Checks a promise to pay against the open balance, the date range and the
 * promises already logged. Shared by CO_CheckPromise and CO_SavePromise, so
 * that every rule is checked again when it is saved.
 */
public with sharing class CO_PromiseChecker {
  /** How far ahead a promise date can be. Edit to match your policy. */
  public static final Integer MAX_DAYS_AHEAD = 60;
  private static final Pattern AMOUNT = Pattern.compile(
    '(\\d{1,12}|\\d{1,3}(,\\d{3}){1,3})(\\.\\d{1,2})?'
  );

  /** What the user asked to log. */
  public class Order {
    public String accountRef;
    public String amount;
    public String currencyCode;
    public String promiseDate;
  }

  /** A checked promise, or why it can't be logged. */
  public class Proposal {
    public Id accountId;
    public String accountName;
    public Decimal amount;
    public String currencyCode;
    public Date promiseDate;
    /** Open balance in this currency, disputed invoices included. */
    public Decimal openBalance;
    /** Everything the user is shown and agrees to. */
    public String summary = '';
    public String errorMessage = '';
  }

  /**
   * Checks promises to pay.
   * @param orders The promises to check
   * @return One proposal for each order, in the same order. Saves nothing.
   */
  public static List<Proposal> check(List<Order> orders) {
    List<String> references = new List<String>();
    for (Order item : orders) {
      references.add(item.accountRef);
    }
    List<CO_AccountFinder.Match> matches = CO_AccountFinder.find(references);
    Set<Id> accountIds = new Set<Id>();
    for (CO_AccountFinder.Match match : matches) {
      if (match.record != null) {
        accountIds.add(match.record.Id);
      }
    }
    CO_Ledger.Book book = CO_Ledger.load(accountIds);
    List<Proposal> proposals = new List<Proposal>();
    for (Integer i = 0; i < orders.size(); i++) {
      Proposal result = new Proposal();
      try {
        if (matches[i].record == null) {
          throw new CO_Rules.CollectionsException(matches[i].errorMessage);
        }
        if (book.isTruncated) {
          throw new CO_Rules.CollectionsException(
            'This account has too many open invoices to check a promise.'
          );
        }
        CO_Position position = book.positionsByAccountId.get(
          matches[i].record.Id
        ) ?? new CO_Position(matches[i].record.Id, matches[i].record.Name);
        fill(result, orders[i], position);
      } catch (CO_Rules.CollectionsException e) {
        result.errorMessage = e.getMessage();
      }
      proposals.add(result);
    }
    return proposals;
  }

  /**
   * Checks one promise against one account.
   * @param result Receives the checked values and the summary
   * @param item What the user asked to log
   * @param position The account's open invoices and promises
   */
  @TestVisible
  private static void fill(Proposal result, Order item, CO_Position position) {
    result.accountId = position.accountId;
    result.accountName = position.accountName;
    Map<String, Decimal> undisputed = position.getUndisputedBalance();
    if (undisputed.isEmpty()) {
      throw new CO_Rules.CollectionsException(
        position.accountName +
        ' has no open balance outside a dispute, so there is nothing to promise.'
      );
    }
    result.currencyCode = chooseCurrency(item.currencyCode, undisputed);
    result.amount = parseAmount(item.amount);
    result.promiseDate = parseDate(item.promiseDate);
    Decimal limitAmount = undisputed.get(result.currencyCode);
    if (result.amount > limitAmount) {
      throw new CO_Rules.CollectionsException(
        'The amount is more than the open balance outside disputes, which is ' +
          CO_Rules.formatMoney(limitAmount, result.currencyCode) +
          '.'
      );
    }
    for (
      CO_Position.Promise earlier : position.getPromisesIn(
        CO_Position.PromiseState.WAITING
      )
    ) {
      if (earlier.currencyCode == result.currencyCode) {
        throw new CO_Rules.CollectionsException(
          position.accountName +
            ' already has a promise that is waiting: ' +
            CO_ListPromises.describe(position, earlier) +
            ' If it was replaced, a person must mark it as cancelled first.'
        );
      }
    }
    result.openBalance = CO_Position.sumByCurrency(position.invoices)
      .get(result.currencyCode);
    result.summary =
      'Account: ' +
      result.accountName +
      '\nPromised amount: ' +
      CO_Rules.formatMoney(result.amount, result.currencyCode) +
      '\nTo be paid by: ' +
      CO_Rules.formatDay(result.promiseDate) +
      '\nOpen balance outside disputes: ' +
      CO_Rules.formatMoney(limitAmount, result.currencyCode);
  }

  private static String chooseCurrency(
    String wanted,
    Map<String, Decimal> undisputed
  ) {
    String currencyCode = (wanted ?? '').trim().toUpperCase();
    if (currencyCode == '' && undisputed.size() == 1) {
      return new List<String>(undisputed.keySet())[0];
    }
    if (undisputed.containsKey(currencyCode)) {
      return currencyCode;
    }
    throw new CO_Rules.CollectionsException(
      (currencyCode == ''
          ? 'Which currency? '
          : 'There is no open balance in that currency. ') +
        'Open balance outside disputes: ' +
        CO_Rules.formatTotals(undisputed) +
        '.'
    );
  }

  private static Decimal parseAmount(String value) {
    String cleaned = (value ?? '').trim();
    if (!AMOUNT.matcher(cleaned).matches()) {
      throw new CO_Rules.CollectionsException(
        'The amount is not clear. Give a number such as 1250 or 1250.50.'
      );
    }
    Decimal amount = Decimal.valueOf(cleaned.remove(','));
    if (amount <= 0) {
      throw new CO_Rules.CollectionsException(
        'The amount must be more than zero.'
      );
    }
    return amount;
  }

  private static Date parseDate(String value) {
    String cleaned = (value ?? '').trim();
    Date parsed;
    if (Pattern.matches('\\d{4}-\\d{2}-\\d{2}', cleaned)) {
      List<String> parts = cleaned.split('-');
      parsed = Date.newInstance(
        Integer.valueOf(parts[0]),
        Integer.valueOf(parts[1]),
        Integer.valueOf(parts[2])
      );
    }
    // Impossible dates roll over (30 February becomes 2 March), so compare back.
    if (parsed == null || String.valueOf(parsed) != cleaned) {
      throw new CO_Rules.CollectionsException(
        'The payment date is not a valid date.'
      );
    }
    if (parsed < Date.today()) {
      throw new CO_Rules.CollectionsException(
        'The payment date is in the past.'
      );
    }
    if (parsed > Date.today().addDays(MAX_DAYS_AHEAD)) {
      throw new CO_Rules.CollectionsException(
        'The payment date can be up to ' +
          MAX_DAYS_AHEAD +
          ' days ahead, so by ' +
          CO_Rules.formatDay(Date.today().addDays(MAX_DAYS_AHEAD)) +
          '.'
      );
    }
    return parsed;
  }
}
