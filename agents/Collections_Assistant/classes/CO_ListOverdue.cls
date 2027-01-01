/**
 * Backs Collections_Assistant action list_overdue: target "apex://CO_ListOverdue".
 * Overdue accounts in priority order, ten at a time. Read-only.
 */
public with sharing class CO_ListOverdue {
  private static final Integer PAGE_SIZE = 10;

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Page'
      description='Page of the list to return: 1 for the ten most urgent accounts, 2 for the next ten'
    )
    public String page;
  }

  /** The list, ready to show. */
  public class Result {
    @InvocableVariable(
      label='Overdue List'
      description='Overdue accounts in priority order, with the rule and the reasons'
    )
    public String overdueList = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the data was read'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the data could not be read'
    )
    public String errorMessage = '';
  }

  /** One account in the list. Sorts by points, then age, then name. */
  private class Row implements Comparable {
    private CO_Position position;
    private CO_Rules.Score score;
    private Integer oldestDays;

    private Row(CO_Position position, Map<String, CO_Rules.Band> bands) {
      this.position = position;
      this.score = CO_Rules.getScore(position, bands);
      this.oldestDays = position.getOldestDaysOverdue();
    }

    /**
     * Compares urgency.
     * @param other The row to compare with
     * @return Less than 0 if this row is more urgent
     */
    public Integer compareTo(Object other) {
      Row that = (Row) other;
      if (score.points != that.score.points) {
        return that.score.points - score.points;
      }
      if (oldestDays != that.oldestDays) {
        return that.oldestDays - oldestDays;
      }
      Integer byName = position.accountName.compareTo(
        that.position.accountName
      );
      return byName != 0
        ? byName
        : String.valueOf(position.accountId)
            .compareTo(String.valueOf(that.position.accountId));
    }
  }

  /**
   * Lists overdue accounts.
   * @param requests The pages to return
   * @return One list for each request
   */
  @InvocableMethod(
    label='CO List Overdue Accounts'
    description='List overdue accounts in priority order, with amounts by currency and the reasons for the order (read-only)'
  )
  public static List<Result> execute(List<Request> requests) {
    CO_Ledger.Book book;
    try {
      book = CO_Ledger.load(null);
    } catch (QueryException e) {
      book = null;
    }
    List<CO_Position> ranked = book == null
      ? new List<CO_Position>()
      : rank(book.positionsByAccountId.values(), CO_Rules.getBands());
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      if (book == null) {
        result.errorMessage = CO_Rules.UNAVAILABLE;
      } else {
        result.overdueList = describe(book, ranked, request.page);
        result.isSuccess = true;
      }
      results.add(result);
    }
    return results;
  }

  /**
   * Puts accounts in priority order. Leaves out those with nothing to collect.
   * @param positions Accounts with their open invoices and promises
   * @param bands Amount bands by currency code
   * @return The accounts to chase, most urgent first
   */
  @TestVisible
  private static List<CO_Position> rank(
    List<CO_Position> positions,
    Map<String, CO_Rules.Band> bands
  ) {
    List<Row> rows = new List<Row>();
    for (CO_Position position : positions) {
      if (position.getOldestDaysOverdue() > 0) {
        rows.add(new Row(position, bands));
      }
    }
    rows.sort();
    List<CO_Position> ranked = new List<CO_Position>();
    for (Row item : rows) {
      ranked.add(item.position);
    }
    return ranked;
  }

  private static String describe(
    CO_Ledger.Book book,
    List<CO_Position> ranked,
    String page
  ) {
    Integer pages = Math.max(1, (ranked.size() + PAGE_SIZE - 1) / PAGE_SIZE);
    Integer pageNumber = page != null && page.trim().isNumeric()
      ? Math.max(1, Integer.valueOf(page.trim().right(6)))
      : 1;
    pageNumber = Math.min(pages, pageNumber);
    List<String> lines = new List<String>{
      'Today: ' + CO_Rules.formatDay(Date.today()),
      'Overdue accounts with something to collect, among those you can see: ' +
      ranked.size() +
      '. Page ' +
      pageNumber +
      ' of ' +
      pages +
      ', most urgent first.'
    };
    Map<String, CO_Rules.Band> bands = CO_Rules.getBands();
    Integer firstIndex = (pageNumber - 1) * PAGE_SIZE;
    for (
      Integer i = firstIndex;
      i < Math.min(firstIndex + PAGE_SIZE, ranked.size());
      i++
    ) {
      lines.add(i + 1 + '. ' + describeAccount(ranked[i], bands));
    }
    lines.addAll(describeGaps(book));
    lines.add('Rule: ' + CO_Rules.RULE);
    return String.join(lines, '\n');
  }

  private static String describeAccount(
    CO_Position position,
    Map<String, CO_Rules.Band> bands
  ) {
    CO_Rules.Score score = CO_Rules.getScore(position, bands);
    List<CO_Position.Invoice> disputed = new List<CO_Position.Invoice>();
    for (CO_Position.Invoice item : position.getDisputed()) {
      if (item.getDaysOverdue() > 0) {
        disputed.add(item);
      }
    }
    List<String> promised = new List<String>();
    for (
      CO_Position.Promise item : position.getPromisesIn(
        CO_Position.PromiseState.WAITING
      )
    ) {
      promised.add(
        CO_Rules.formatMoney(item.amount, item.currencyCode) +
          ' by ' +
          CO_Rules.formatDay(item.promiseDate)
      );
    }
    return position.accountName +
      ': overdue ' +
      CO_Rules.formatTotals(
        CO_Position.sumByCurrency(position.getCollectable())
      ) +
      '. Priority ' +
      score.points +
      ' (' +
      score.reasons +
      ').' +
      (disputed.isEmpty()
        ? ''
        : ' Left out because of a dispute: ' +
          CO_Rules.formatTotals(CO_Position.sumByCurrency(disputed)) +
          '.') +
      (promised.isEmpty()
        ? ''
        : ' Promise waiting: ' + String.join(promised, '; ') + '.');
  }

  // What the list leaves out, so that it never looks complete when it is not.
  private static List<String> describeGaps(CO_Ledger.Book book) {
    List<String> lines = new List<String>();
    Integer onlyDisputed = 0;
    for (CO_Position position : book.positionsByAccountId.values()) {
      if (
        position.getOldestDaysOverdue() == 0 &&
        hasOverdue(position.getDisputed())
      ) {
        onlyDisputed++;
      }
    }
    if (onlyDisputed > 0) {
      lines.add(
        'Not listed: accounts whose overdue invoices are all in dispute: ' +
          onlyDisputed +
          '.'
      );
    }
    if (book.overdueWithoutAccount > 0) {
      lines.add(
        'Not listed: overdue invoices whose contact has no account you can see: ' +
          book.overdueWithoutAccount +
          '.'
      );
    }
    if (book.withoutDueDate > 0) {
      lines.add(
        'Not counted: open invoices without a due date: ' +
          book.withoutDueDate +
          '.'
      );
    }
    if (book.isTruncated) {
      lines.add(
        'Warning: only the ' +
          CO_Ledger.MAX_INVOICES +
          ' open invoices with the earliest due dates were read, so this list may be incomplete.'
      );
    }
    return lines;
  }

  private static Boolean hasOverdue(List<CO_Position.Invoice> items) {
    for (CO_Position.Invoice item : items) {
      if (item.getDaysOverdue() > 0) {
        return true;
      }
    }
    return false;
  }
}
