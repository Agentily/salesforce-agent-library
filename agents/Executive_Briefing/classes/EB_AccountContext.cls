/** Backs Executive_Briefing action gather_context — target: "apex://EB_AccountContext" */
public with sharing class EB_AccountContext {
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
      label='Account Id'
      description='Echo of the requested Account Id'
    )
    public String accountId;
    @InvocableVariable(
      label='Account Summary'
      description='Compact plain-text account overview: name, industry, type, owner, primary contacts, recent activity recency'
    )
    public String accountSummary;
    @InvocableVariable(
      label='Is Success'
      description='Whether the account overview was built'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if the overview could not be built'
    )
    public String errorMessage;
  }
  /**
   * Read an Account plus its primary contacts and recent activity and return a compact account overview.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Gather Account Context'
    description='Read an Account plus its primary contacts and recent activity and return a compact account overview'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      res.accountId = r.accountId;
      try {
        List<Account> accts = [
          SELECT Id, Name, Industry, Type, Owner.Name, LastActivityDate
          FROM Account
          WHERE Id = :r.accountId
          WITH USER_MODE
          LIMIT 1
        ];
        if (accts.isEmpty()) {
          res.isSuccess = false;
          res.errorMessage = 'Account not found: ' + r.accountId;
          res.accountSummary = 'No Account found for Id ' + r.accountId;
          out.add(res);
          continue;
        }
        Account acct = accts[0];

        List<OpportunityContactRole> roles = [
          SELECT Contact.Name, Role, IsPrimary
          FROM OpportunityContactRole
          WHERE Opportunity.AccountId = :acct.Id
          WITH USER_MODE
          ORDER BY IsPrimary DESC
          LIMIT 10
        ];

        List<Contact> contacts = new List<Contact>();
        if (roles.isEmpty()) {
          contacts = [
            SELECT Name, Title
            FROM Contact
            WHERE AccountId = :acct.Id
            WITH USER_MODE
            ORDER BY CreatedDate DESC
            LIMIT 5
          ];
        }

        res.accountSummary = buildSummary(acct, roles, contacts);
        res.isSuccess = true;
      } catch (Exception e) {
        res.isSuccess = false;
        res.errorMessage = safeMessage(e);
        if (res.accountSummary == null) {
          res.accountSummary = 'Unable to build overview for Id ' + r.accountId;
        }
      }
      out.add(res);
    }
    return out;
  }

  private static String buildSummary(
    Account acct,
    List<OpportunityContactRole> roles,
    List<Contact> contacts
  ) {
    List<String> lines = new List<String>();
    lines.add('ACCOUNT: ' + acct.Name);
    lines.add(
      'Industry: ' +
        valueOrDash(acct.Industry) +
        ' | Type: ' +
        valueOrDash(acct.Type)
    );
    String ownerName = acct.Owner == null ? '-' : valueOrDash(acct.Owner.Name);
    lines.add('Owner: ' + ownerName);
    lines.add(
      'Last Activity: ' +
      (acct.LastActivityDate == null
        ? 'none on record'
        : String.valueOf(acct.LastActivityDate))
    );

    lines.add('');
    lines.add('PRIMARY CONTACTS:');
    if (!roles.isEmpty()) {
      Set<String> seen = new Set<String>();
      for (OpportunityContactRole ocr : roles) {
        String nm = ocr.Contact == null ? 'Unknown' : ocr.Contact.Name;
        if (seen.contains(nm)) {
          continue;
        }
        seen.add(nm);
        lines.add(
          '- ' +
            nm +
            ' (' +
            valueOrDash(ocr.Role) +
            ')' +
            (ocr.IsPrimary ? ' [primary]' : '')
        );
      }
    } else if (!contacts.isEmpty()) {
      for (Contact c : contacts) {
        lines.add('- ' + c.Name + ' (' + valueOrDash(c.Title) + ')');
      }
    } else {
      lines.add('- none on record');
    }

    String summary = String.join(lines, '\n');
    return truncate(summary, 1500);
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
