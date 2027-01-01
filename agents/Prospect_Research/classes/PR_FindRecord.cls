/**
 * Backs find_record. Target: "apex://PR_FindRecord"
 * Finds the account, contact or open lead the seller means. It never guesses:
 * when several match, it returns them so the agent can ask which one.
 */
public with sharing class PR_FindRecord {
  private static final Integer MAX_CHOICES = 10;
  private static final Integer MAX_ROWS = 1000;
  private static final Integer MIN_SEARCH_LENGTH = 2;
  private static final String NO_VALUE = 'none';
  private static final Set<String> KINDS = new Set<String>{
    'account',
    'contact',
    'lead'
  };

  /** What to look for. */
  public class Request {
    @InvocableVariable(
      label='Search Text'
      description='Name, email address or record Id'
      required=true
    )
    public String searchText;
    @InvocableVariable(
      label='Record Type'
      description='account, contact, lead or any'
    )
    public String recordType;
    @InvocableVariable(
      label='Company Name'
      description='Company the person works for, to narrow the search'
    )
    public String companyName;
  }

  /** One record, several to choose from, or why there is none. */
  public class Result {
    @InvocableVariable(
      label='Record Id'
      description='Id of the record, when exactly one matched'
    )
    public String recordId = NO_VALUE;
    @InvocableVariable(
      label='Record Label'
      description='Name, type and Id of the record, when exactly one matched'
    )
    public String recordLabel = NO_VALUE;
    @InvocableVariable(
      label='Record Name'
      description='Name, job title and company to show the seller, when exactly one matched'
    )
    public String recordName = NO_VALUE;
    @InvocableVariable(
      label='Choices'
      description='Matching records to choose from, when several matched'
    )
    public String choices = NO_VALUE;
    @InvocableVariable(
      label='Is Success'
      description='Whether exactly one record matched'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why no single record was chosen'
    )
    public String errorMessage = NO_VALUE;
  }

  private class Match {
    private Id recordId;
    private String name;
    private String detail;
    private String company;
    private String email;
    private String kind;

    private String getDisplayName() {
      return PR_TextUtil.joinFilled(new List<String>{ name, detail, company });
    }

    private String describe() {
      return getDisplayName() + ' (' + kind + ', Id ' + recordId + ')';
    }
  }

  private class Search {
    private Set<Id> recordIds = new Set<Id>();
    private Set<String> namePatterns = new Set<String>();
    private Set<String> emails = new Set<String>();
    private List<Match> matches = new List<Match>();
    private Boolean isComplete = true;
  }

  /**
   * Finds the record for each search.
   * @param requests Searches to run
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Find Prospect Record'
    description='Find an account, contact or open lead by name, email address or Id'
  )
  public static List<Result> execute(List<Request> requests) {
    Search search = new Search();
    for (Request request : requests) {
      String searchText = PR_TextUtil.toText(request.searchText);
      Id recordId = PR_TextUtil.toRecordId(searchText);
      if (recordId != null) {
        search.recordIds.add(recordId);
      } else if (searchText.contains('@')) {
        search.emails.add(searchText);
      } else if (searchText.length() >= MIN_SEARCH_LENGTH) {
        search.namePatterns.add('%' + escapeWildcards(searchText) + '%');
      }
    }
    findAccounts(search);
    findContacts(search);
    findLeads(search);
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      results.add(buildResult(request, search));
    }
    return results;
  }

  private static Result buildResult(Request request, Search search) {
    Result result = new Result();
    String searchText = PR_TextUtil.toText(request.searchText);
    if (searchText.length() < MIN_SEARCH_LENGTH) {
      result.errorMessage = 'Give at least two letters of a name, an email address or a record Id.';
      return result;
    }
    List<Match> matches = getMatches(request, searchText, search.matches);
    Boolean isOutsideFilters = false;
    if (matches.isEmpty()) {
      // The type or company may be wrong, so offer the others without choosing.
      matches = getMatches(null, searchText, search.matches);
      isOutsideFilters = !matches.isEmpty();
    }
    if (matches.isEmpty()) {
      result.errorMessage =
        'No matching account, contact or open lead was found among the records you can see.' +
        (search.isComplete
          ? ''
          : ' Some record types could not be searched with your access.');
    } else if (matches.size() == 1 && !isOutsideFilters) {
      result.isSuccess = true;
      result.recordId = matches[0].recordId;
      result.recordLabel = matches[0].describe();
      result.recordName = matches[0].getDisplayName();
    } else {
      List<String> lines = new List<String>();
      for (Integer i = 0; i < matches.size() && i < MAX_CHOICES; i++) {
        lines.add((i + 1) + '. ' + matches[i].describe());
      }
      result.choices = String.join(lines, '\n');
      result.errorMessage = isOutsideFilters
        ? 'Nothing matched with that record type and company, but the name is on file.'
        : matches.size() + ' records matched.';
      if (matches.size() > MAX_CHOICES) {
        result.errorMessage +=
          ' Only the first ' +
          MAX_CHOICES +
          ' are listed, so a fuller name helps.';
      }
    }
    return result;
  }

  /** Matches with exact names first. Without a request, type and company are ignored. */
  private static List<Match> getMatches(
    Request request,
    String searchText,
    List<Match> candidates
  ) {
    List<Match> exactMatches = new List<Match>();
    List<Match> partialMatches = new List<Match>();
    Id recordId = PR_TextUtil.toRecordId(searchText);
    for (Match candidate : candidates) {
      if (recordId != null) {
        if (candidate.recordId == recordId) {
          exactMatches.add(candidate);
        }
      } else if (
        (request == null || isWithinFilters(candidate, request)) &&
        isTextMatch(candidate, searchText)
      ) {
        if (candidate.name.equalsIgnoreCase(searchText)) {
          exactMatches.add(candidate);
        } else {
          partialMatches.add(candidate);
        }
      }
    }
    exactMatches.addAll(partialMatches);
    return exactMatches;
  }

  private static Boolean isWithinFilters(Match candidate, Request request) {
    String kind = PR_TextUtil.toText(request.recordType).toLowerCase();
    String company = PR_TextUtil.toText(request.companyName);
    Boolean isKindWanted = !KINDS.contains(kind) || candidate.kind == kind;
    Boolean isCompanyWanted =
      company == '' ||
      candidate.kind == 'account' ||
      candidate.company.containsIgnoreCase(company);
    return isKindWanted && isCompanyWanted;
  }

  private static Boolean isTextMatch(Match candidate, String searchText) {
    if (searchText.contains('@')) {
      return searchText.equalsIgnoreCase(candidate.email);
    }
    return candidate.name.containsIgnoreCase(searchText) ||
      (candidate.kind == 'lead' &&
      candidate.company.containsIgnoreCase(searchText));
  }

  private static void findAccounts(Search search) {
    try {
      for (Account record : [
        SELECT Name, Industry
        FROM Account
        WHERE Id IN :search.recordIds OR Name LIKE :search.namePatterns
        WITH USER_MODE
        ORDER BY Name, Id
        LIMIT :MAX_ROWS
      ]) {
        addMatch(search, record, 'account', record.Industry, null, null);
      }
    } catch (QueryException noAccess) {
      search.isComplete = false;
    }
  }

  private static void findContacts(Search search) {
    try {
      for (Contact record : [
        SELECT Name, Title, Email, Account.Name
        FROM Contact
        WHERE
          Id IN :search.recordIds
          OR Name LIKE :search.namePatterns
          OR Email IN :search.emails
        WITH USER_MODE
        ORDER BY Name, Id
        LIMIT :MAX_ROWS
      ]) {
        addMatch(
          search,
          record,
          'contact',
          record.Title,
          record.Account?.Name,
          record.Email
        );
      }
    } catch (QueryException noAccess) {
      search.isComplete = false;
    }
  }

  private static void findLeads(Search search) {
    try {
      for (Lead record : [
        SELECT Name, Title, Email, Company
        FROM Lead
        WHERE
          IsConverted = FALSE
          AND (Id IN :search.recordIds
          OR Name LIKE :search.namePatterns
          OR Company LIKE :search.namePatterns
          OR Email IN :search.emails)
        WITH USER_MODE
        ORDER BY Name, Id
        LIMIT :MAX_ROWS
      ]) {
        addMatch(
          search,
          record,
          'lead',
          record.Title,
          record.Company,
          record.Email
        );
      }
    } catch (QueryException noAccess) {
      search.isComplete = false;
    }
  }

  private static void addMatch(
    Search search,
    SObject record,
    String kind,
    String detail,
    String company,
    String email
  ) {
    Match found = new Match();
    found.recordId = record.Id;
    found.kind = kind;
    found.name = PR_TextUtil.toLine((String) record.get('Name'));
    found.detail = PR_TextUtil.toLine(detail);
    found.company = PR_TextUtil.toLine(company);
    found.email = email;
    search.matches.add(found);
  }

  /** Makes % and _ in a name match only themselves. */
  private static String escapeWildcards(String value) {
    return value.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_');
  }
}
