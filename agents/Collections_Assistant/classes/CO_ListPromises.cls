/**
 * Backs Collections_Assistant action list_promises: target "apex://CO_ListPromises".
 * Promises that are due soon and promises that were broken. Read-only.
 */
public with sharing class CO_ListPromises {
  private static final Integer LISTED = 15;
  private static final Integer DEFAULT_DAYS_AHEAD = 7;
  private static final Integer MAX_DAYS_AHEAD = 60;

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Days Ahead'
      description='How many days ahead to look for promises that are due: 0 for today only, 60 at most'
    )
    public String daysAhead;
  }

  /** The list, ready to show. */
  public class Result {
    @InvocableVariable(
      label='Promise List'
      description='Broken promises, and promises due in the period'
    )
    public String promiseList = '';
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

  /**
   * Lists promises.
   * @param requests The periods to look at
   * @return One list for each request
   */
  @InvocableMethod(
    label='CO List Promises'
    description='List promises to pay that were broken, and those due in the next days (read-only)'
  )
  public static List<Result> execute(List<Request> requests) {
    CO_Ledger.Book book;
    try {
      book = CO_Ledger.load(null);
    } catch (QueryException e) {
      book = null;
    }
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      if (book == null) {
        result.errorMessage = CO_Rules.UNAVAILABLE;
      } else {
        result.promiseList = describeAll(book, request.daysAhead);
        result.isSuccess = true;
      }
      results.add(result);
    }
    return results;
  }

  /**
   * Describes one promise.
   * @param position The account's open invoices and promises
   * @param item One of its promises
   * @return The promise in one line, with its state
   */
  public static String describe(
    CO_Position position,
    CO_Position.Promise item
  ) {
    CO_Position.PromiseState state = position.getStateOf(item);
    String stateText = 'waiting, not due yet';
    if (state == CO_Position.PromiseState.MET) {
      stateText = 'met, a person can mark it as kept';
    } else if (state == CO_Position.PromiseState.BROKEN) {
      Integer days = item.promiseDate.daysBetween(Date.today());
      stateText = 'broken, ' + days + (days == 1 ? ' day' : ' days') + ' late';
    } else if (item.promiseDate == Date.today()) {
      stateText = 'due today';
    }
    return item.promiseNumber +
      ', ' +
      CO_Rules.formatMoney(item.amount, item.currencyCode) +
      ' by ' +
      CO_Rules.formatDay(item.promiseDate) +
      ': ' +
      stateText +
      '. Balance down by ' +
      CO_Rules.formatMoney(
        position.getReductionSince(item),
        item.currencyCode
      ) +
      ' since it was logged.';
  }

  private static String describeAll(CO_Ledger.Book book, String daysAhead) {
    Integer days = daysAhead != null && daysAhead.trim().isNumeric()
      ? Math.min(MAX_DAYS_AHEAD, Integer.valueOf(daysAhead.trim().right(6)))
      : DEFAULT_DAYS_AHEAD;
    Date lastDay = Date.today().addDays(days);
    List<String> broken = new List<String>();
    List<String> due = new List<String>();
    for (CO_Position position : book.positionsByAccountId.values()) {
      for (CO_Position.Promise item : position.promises) {
        CO_Position.PromiseState state = position.getStateOf(item);
        // The date comes first, so that sorting the lines sorts by date.
        String line =
          String.valueOf(item.promiseDate) +
          position.accountName +
          ': ' +
          describe(position, item);
        if (state == CO_Position.PromiseState.BROKEN) {
          broken.add(line);
        } else if (
          state == CO_Position.PromiseState.WAITING &&
          item.promiseDate <= lastDay
        ) {
          due.add(line);
        }
      }
    }
    List<String> lines = new List<String>{
      'Today: ' + CO_Rules.formatDay(Date.today())
    };
    lines.addAll(describeGroup('Broken promises', broken));
    lines.addAll(
      describeGroup('Promises due by ' + CO_Rules.formatDay(lastDay), due)
    );
    if (book.isTruncated) {
      lines.add(
        'Warning: not all open invoices could be read, so a promise may look met when it is not.'
      );
    }
    return String.join(lines, '\n');
  }

  private static List<String> describeGroup(
    String title,
    List<String> datedLines
  ) {
    datedLines.sort();
    List<String> lines = new List<String>{
      title +
      ', among accounts you can see: ' +
      datedLines.size()
    };
    for (Integer i = 0; i < Math.min(LISTED, datedLines.size()); i++) {
      lines.add('- ' + datedLines[i].substring('yyyy-MM-dd'.length()));
    }
    if (datedLines.size() > LISTED) {
      lines.add('- and ' + (datedLines.size() - LISTED) + ' more');
    }
    return lines;
  }
}
