/** Backs Opportunity_Strategy action find_similar_deals — target: "apex://OS_SimilarDeals" */
public with sharing class OS_SimilarDeals {
  public class Request {
    @InvocableVariable(
      label='Opportunity Id'
      description='Opportunity record Id'
      required=true
    )
    public String opportunityId;
  }
  public class Result {
    @InvocableVariable(
      label='Similar Deals Summary'
      description='Compact multi-line summary of comparable won deals'
    )
    public String similarDealsSummary;
    @InvocableVariable(
      label='Match Count'
      description='Number of comparable won deals found'
    )
    public String matchCount;
    @InvocableVariable(
      label='Is Success'
      description='Whether the lookup succeeded'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if the lookup failed'
    )
    public String errorMessage;
  }
  /**
   * Find comparable ClosedWon opportunities with a similar profile.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Find Similar Won Deals'
    description='Find comparable ClosedWon opportunities with a similar profile'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      out.add(handle(r));
    }
    return out;
  }
  private static Result handle(Request r) {
    Result res = new Result();
    try {
      Id targetId = (Id) r.opportunityId;
      List<Opportunity> targets = [
        SELECT Id, Amount, Type, Account.Industry
        FROM Opportunity
        WHERE Id = :targetId
        WITH USER_MODE
        LIMIT 1
      ];
      if (targets.isEmpty()) {
        res.isSuccess = false;
        res.errorMessage = 'Opportunity not found: ' + r.opportunityId;
        res.matchCount = '0';
        res.similarDealsSummary = '';
        return res;
      }
      Opportunity target = targets[0];
      List<Opportunity> deals = findComparable(target);
      res.similarDealsSummary = buildSummary(deals);
      res.matchCount = String.valueOf(deals.size());
      res.isSuccess = true;
    } catch (Exception e) {
      res.isSuccess = false;
      res.errorMessage = safeMessage(e);
      res.matchCount = '0';
      res.similarDealsSummary = '';
    }
    return res;
  }
  private static List<Opportunity> findComparable(Opportunity target) {
    Id targetId = target.Id;
    Decimal amount = target.Amount;
    String industry = target.Account != null ? target.Account.Industry : null;
    // Defensive: only add filters we actually have values for.
    if (amount != null && industry != null) {
      Decimal low = amount * 0.5;
      Decimal high = amount * 1.5;
      return [
        SELECT Id, Name, Amount, CloseDate, Account.Name, Account.Industry
        FROM Opportunity
        WHERE
          IsWon = TRUE
          AND Id != :targetId
          AND Account.Industry = :industry
          AND Amount >= :low
          AND Amount <= :high
        WITH USER_MODE
        ORDER BY CloseDate DESC
        LIMIT 5
      ];
    } else if (amount != null) {
      Decimal low = amount * 0.5;
      Decimal high = amount * 1.5;
      return [
        SELECT Id, Name, Amount, CloseDate, Account.Name, Account.Industry
        FROM Opportunity
        WHERE
          IsWon = TRUE
          AND Id != :targetId
          AND Amount >= :low
          AND Amount <= :high
        WITH USER_MODE
        ORDER BY CloseDate DESC
        LIMIT 5
      ];
    } else if (industry != null) {
      return [
        SELECT Id, Name, Amount, CloseDate, Account.Name, Account.Industry
        FROM Opportunity
        WHERE IsWon = TRUE AND Id != :targetId AND Account.Industry = :industry
        WITH USER_MODE
        ORDER BY CloseDate DESC
        LIMIT 5
      ];
    }
    return [
      SELECT Id, Name, Amount, CloseDate, Account.Name, Account.Industry
      FROM Opportunity
      WHERE IsWon = TRUE AND Id != :targetId
      WITH USER_MODE
      ORDER BY CloseDate DESC
      LIMIT 5
    ];
  }
  private static String buildSummary(List<Opportunity> deals) {
    if (deals == null || deals.isEmpty()) {
      return 'No comparable won deals found.';
    }
    List<String> lines = new List<String>();
    for (Opportunity o : deals) {
      String acct = o.Account != null &&
        o.Account.Name != null
        ? o.Account.Name
        : 'Unknown Account';
      String amt = o.Amount != null ? String.valueOf(o.Amount) : 'N/A';
      String close = o.CloseDate != null ? String.valueOf(o.CloseDate) : 'N/A';
      lines.add(o.Name + ' — ' + acct + ' — ' + amt + ' — ' + close);
    }
    return String.join(lines, '\n');
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    return 'Something went wrong. You may not have access to this data.';
  }
}
