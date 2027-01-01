/** Backs Renewal action find_expiring — target: "apex://RN_ExpiringContracts" */
public with sharing class RN_ExpiringContracts {
  public class Request {
    @InvocableVariable(
      label='Days Ahead'
      description='Window in days'
      required=false
    )
    public String daysAhead;
  }
  public class Result {
    @InvocableVariable(
      label='Contracts Summary'
      description='One line per expiring contract'
    )
    public String contractsSummary;
    @InvocableVariable(
      label='Match Count'
      description='Number of contracts found, as text'
    )
    public String matchCount;
    @InvocableVariable(
      label='Is Success'
      description='Whether the query ran successfully'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if the query failed'
    )
    public String errorMessage;
  }
  /**
   * Find contracts expiring within a window.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Find Expiring Contracts'
    description='Find contracts expiring within a window'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      Result res = new Result();
      try {
        Integer days = 90;
        if (req != null && String.isNotBlank(req.daysAhead)) {
          try {
            days = Integer.valueOf(req.daysAhead.trim());
          } catch (Exception parseEx) {
            days = 90;
          }
        }
        if (days <= 0) {
          days = 90;
        }
        Date today = Date.today();
        Date cutoff = today.addDays(days);
        List<Contract> contracts = [
          SELECT
            Id,
            AccountId,
            ContractNumber,
            Account.Name,
            EndDate,
            ContractTerm
          FROM Contract
          WHERE EndDate != NULL AND EndDate >= :today AND EndDate <= :cutoff
          WITH USER_MODE
          ORDER BY EndDate ASC
          LIMIT 20
        ];
        res.matchCount = String.valueOf(contracts.size());
        if (contracts.isEmpty()) {
          res.contractsSummary =
            'No contracts expiring in the next ' +
            days +
            ' days.';
        } else {
          List<String> lines = new List<String>();
          for (Contract c : contracts) {
            String acct = (c.Account != null &&
              c.Account.Name != null)
              ? c.Account.Name
              : 'Unknown Account';
            lines.add(
              c.ContractNumber +
                ' — ' +
                acct +
                ' — ends ' +
                String.valueOf(c.EndDate) +
                ' — Contract Id ' +
                c.Id +
                ', Account Id ' +
                c.AccountId
            );
          }
          res.contractsSummary = String.join(lines, '\n');
        }
        res.isSuccess = true;
      } catch (Exception ex) {
        res.isSuccess = false;
        res.errorMessage = ex.getMessage();
      }
      out.add(res);
    }
    return out;
  }
}
