/**
 * What one account owes, in memory: its open invoices and open promises.
 * Holds the date and balance arithmetic. Reads and saves nothing.
 */
public with sharing class CO_Position {
  /** Where a promise stands, worked out from the open balance. */
  public enum PromiseState {
    WAITING,
    BROKEN,
    MET
  }

  /** One open invoice with something still to pay. */
  public class Invoice {
    public Id invoiceId;
    public String invoiceNumber;
    public Id contactId;
    public String contactName;
    public Date dueDate;
    public Decimal balance;
    public String currencyCode;
    public Datetime createdOn;
    public Boolean isDisputed = false;

    /**
     * Counts how late the invoice is.
     * @return Days since the due date, or 0 if it is not overdue or has no due date
     */
    public Integer getDaysOverdue() {
      return dueDate == null
        ? 0
        : Math.max(0, dueDate.daysBetween(Date.today()));
    }

    /**
     * Tells whether the invoice can go in a reminder.
     * @return Whether it is overdue and not in dispute
     */
    public Boolean isCollectable() {
      return !isDisputed && getDaysOverdue() > 0;
    }
  }

  /** One promise that nobody has marked as kept or cancelled. */
  public class Promise {
    public String promiseNumber;
    public Decimal amount;
    public String currencyCode;
    public Date promiseDate;
    public Datetime createdOn;
    public Decimal openBalanceBefore;
  }

  public Id accountId;
  public String accountName;
  public List<Invoice> invoices = new List<Invoice>();
  public List<Promise> promises = new List<Promise>();

  /**
   * Starts an empty position for one account.
   * @param accountId The account
   * @param accountName Its name
   */
  public CO_Position(Id accountId, String accountName) {
    this.accountId = accountId;
    this.accountName = accountName;
  }

  /**
   * Finds what can be collected.
   * @return Overdue invoices that are not in dispute, in the order they were loaded
   */
  public List<Invoice> getCollectable() {
    List<Invoice> found = new List<Invoice>();
    for (Invoice item : invoices) {
      if (item.isCollectable()) {
        found.add(item);
      }
    }
    return found;
  }

  /**
   * Finds what is in dispute.
   * @return Every open invoice in dispute, overdue or not
   */
  public List<Invoice> getDisputed() {
    List<Invoice> found = new List<Invoice>();
    for (Invoice item : invoices) {
      if (item.isDisputed) {
        found.add(item);
      }
    }
    return found;
  }

  /**
   * Adds up what can be promised.
   * @return Everything open and not in dispute, due or not, by currency
   */
  public Map<String, Decimal> getUndisputedBalance() {
    List<Invoice> found = new List<Invoice>();
    for (Invoice item : invoices) {
      if (!item.isDisputed) {
        found.add(item);
      }
    }
    return sumByCurrency(found);
  }

  /**
   * Finds the age of the oldest debt.
   * @return Days since the due date of the oldest collectable invoice, or 0
   */
  public Integer getOldestDaysOverdue() {
    Integer oldest = 0;
    for (Invoice item : getCollectable()) {
      oldest = Math.max(oldest, item.getDaysOverdue());
    }
    return oldest;
  }

  /**
   * Adds up balances, keeping each currency apart.
   * @param items The invoices to add up
   * @return Total balance by currency code
   */
  public static Map<String, Decimal> sumByCurrency(List<Invoice> items) {
    Map<String, Decimal> totals = new Map<String, Decimal>();
    for (Invoice item : items) {
      totals.put(
        item.currencyCode,
        (totals.get(item.currencyCode) ?? 0) + item.balance
      );
    }
    return totals;
  }

  /**
   * How far the balance has come down since a promise was logged. Invoices
   * created later are left out, so a new invoice does not hide a payment.
   * @param item The promise
   * @return The reduction, never less than 0
   */
  public Decimal getReductionSince(Promise item) {
    Decimal remaining = 0;
    for (Invoice open : invoices) {
      if (
        open.currencyCode == item.currencyCode &&
        open.createdOn <= item.createdOn
      ) {
        remaining += open.balance;
      }
    }
    return Math.max(0, item.openBalanceBefore - remaining);
  }

  /**
   * Works out where a promise stands.
   * @param item The promise
   * @return MET once the balance has come down by the amount promised;
   *         otherwise BROKEN after the promise date, and WAITING until then
   */
  public PromiseState getStateOf(Promise item) {
    if (getReductionSince(item) >= item.amount) {
      return PromiseState.MET;
    }
    return item.promiseDate < Date.today()
      ? PromiseState.BROKEN
      : PromiseState.WAITING;
  }

  /**
   * Finds promises by state.
   * @param state The state to look for
   * @return The account's promises in that state
   */
  public List<Promise> getPromisesIn(PromiseState state) {
    List<Promise> found = new List<Promise>();
    for (Promise item : promises) {
      if (getStateOf(item) == state) {
        found.add(item);
      }
    }
    return found;
  }
}
