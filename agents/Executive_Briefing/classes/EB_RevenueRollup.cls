/** Backs Executive_Briefing action summarize_revenue — target: "apex://EB_RevenueRollup" */
public with sharing class EB_RevenueRollup {
  public class Request {
    @InvocableVariable(
      label='Account Id'
      description='Account record Id'
      required=true
    )
    public String accountId;
  }
  public class Result {
    @InvocableVariable(
      label='Revenue Summary'
      description='Compact plain-text commercial summary: open pipeline count/value, won-this-year, lost count, largest open opps'
    )
    public String revenueSummary;
    @InvocableVariable(
      label='Is Success'
      description='Whether the revenue summary was built'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if the summary could not be built'
    )
    public String errorMessage;
  }
  /**
   * Roll up an Account Opportunities into a commercial summary.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Summarize Account Revenue'
    description='Roll up an Account Opportunities into a commercial summary'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      try {
        if (String.isBlank(r.accountId)) {
          res.isSuccess = false;
          res.errorMessage = 'Account Id is required';
          res.revenueSummary = 'No Account Id provided';
          out.add(res);
          continue;
        }

        List<Account> accts = [
          SELECT Id, Name
          FROM Account
          WHERE Id = :r.accountId
          WITH USER_MODE
          LIMIT 1
        ];
        if (accts.isEmpty()) {
          res.isSuccess = false;
          res.errorMessage = 'Account not found: ' + r.accountId;
          res.revenueSummary = 'No Account found for Id ' + r.accountId;
          out.add(res);
          continue;
        }

        List<Opportunity> opps = [
          SELECT Name, StageName, Amount, CloseDate, IsClosed, IsWon
          FROM Opportunity
          WHERE AccountId = :r.accountId
          WITH USER_MODE
          ORDER BY Amount DESC NULLS LAST
          LIMIT 200
        ];

        res.revenueSummary = buildSummary(accts[0], opps);
        res.isSuccess = true;
      } catch (Exception e) {
        res.isSuccess = false;
        res.errorMessage = safeMessage(e);
        if (res.revenueSummary == null) {
          res.revenueSummary =
            'Unable to build revenue summary for Id ' + r.accountId;
        }
      }
      out.add(res);
    }
    return out;
  }

  private static String buildSummary(Account acct, List<Opportunity> opps) {
    Integer openCount = 0;
    Decimal openValue = 0;
    Decimal wonThisYear = 0;
    Integer lostCount = 0;
    List<Opportunity> openOpps = new List<Opportunity>();
    Integer currentYear = Date.today().year();

    for (Opportunity o : opps) {
      if (!o.IsClosed) {
        openCount++;
        if (o.Amount != null) {
          openValue += o.Amount;
        }
        openOpps.add(o);
      } else if (o.IsWon) {
        if (
          o.CloseDate != null &&
          o.CloseDate.year() == currentYear &&
          o.Amount != null
        ) {
          wonThisYear += o.Amount;
        }
      } else {
        lostCount++;
      }
    }

    List<String> lines = new List<String>();
    lines.add('COMMERCIAL SUMMARY: ' + acct.Name);
    lines.add(
      'Open pipeline: ' +
        openCount +
        ' opportunit' +
        (openCount == 1 ? 'y' : 'ies') +
        ' worth ' +
        formatAmount(openValue)
    );
    lines.add(
      'Won this year (' + currentYear + '): ' + formatAmount(wonThisYear)
    );
    lines.add('Lost opportunities: ' + lostCount);

    lines.add('');
    lines.add('LARGEST OPEN OPPORTUNITIES:');
    if (openOpps.isEmpty()) {
      lines.add('- none on record');
    } else {
      Integer shown = 0;
      for (Opportunity o : openOpps) {
        if (shown >= 5) {
          break;
        }
        shown++;
        lines.add(
          '- ' +
            o.Name +
            ' [' +
            valueOrDash(o.StageName) +
            '] ' +
            formatAmount(o.Amount) +
            (o.CloseDate == null ? '' : ' close ' + String.valueOf(o.CloseDate))
        );
      }
    }

    return truncate(String.join(lines, '\n'), 1500);
  }

  private static String formatAmount(Decimal amt) {
    if (amt == null) {
      return '-';
    }
    return amt.setScale(0).format();
  }

  private static String valueOrDash(String v) {
    return String.isBlank(v) ? '-' : v;
  }

  private static String truncate(String v, Integer max) {
    if (v == null) {
      return '';
    }
    return v.length() > max ? v.substring(0, max) : v;
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    return 'Something went wrong. You may not have access to this data.';
  }
}
