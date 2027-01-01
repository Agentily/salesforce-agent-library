/** Reads service issues as the running user. Issues in Draft are never returned. */
public with sharing class PO_IssueFinder {
  public static final String ACTIVE = 'Active';
  private static final String DRAFT = 'Draft';
  private static final Integer MINIMUM_NAME_LENGTH = 3;
  private static final Integer MAX_ISSUES = 1000;
  private static final Integer MAX_SUGGESTIONS = 5;

  /** The issue a reference points to, or why there is none. */
  public class Match {
    public PO_Service_Issue__c record;
    public String errorMessage = '';
  }

  /**
   * Lists issues that customers can be told about.
   * @return Active issues the user can see, newest start first
   */
  public static List<PO_Service_Issue__c> getActive() {
    return [
      SELECT
        Name,
        Start__c,
        End__c,
        Keyword__c,
        Product__r.Name,
        Wording_Approved__c,
        Customer_Wording__c
      FROM PO_Service_Issue__c
      WHERE Status__c = :ACTIVE
      WITH USER_MODE
      ORDER BY Start__c DESC, Name, Id
      LIMIT :MAX_ISSUES
    ];
  }

  /**
   * Checks whether customers may be told about an issue.
   * @param issue An issue from this class
   * @return True if its wording is filled in and approved
   */
  public static Boolean hasApprovedWording(PO_Service_Issue__c issue) {
    return issue.Wording_Approved__c &&
      String.isNotBlank(issue.Customer_Wording__c);
  }

  /**
   * Finds issues by record Id or title.
   * @param references Record Ids, titles or parts of titles
   * @return One match for each reference
   */
  public static List<Match> find(List<String> references) {
    Set<Id> issueIds = new Set<Id>();
    Set<String> titlePatterns = new Set<String>();
    for (String reference : references) {
      Id issueId = toIssueId(reference);
      if (issueId != null) {
        issueIds.add(issueId);
      } else if (isSearchable(reference)) {
        titlePatterns.add(PO_Text.toContainsPattern(clean(reference)));
      }
    }
    List<PO_Service_Issue__c> issues = new List<PO_Service_Issue__c>();
    if (!issueIds.isEmpty() || !titlePatterns.isEmpty()) {
      issues = query(issueIds, titlePatterns);
    }
    List<Match> matches = new List<Match>();
    for (String reference : references) {
      matches.add(choose(reference, issues));
    }
    return matches;
  }

  private static List<PO_Service_Issue__c> query(
    Set<Id> issueIds,
    Set<String> titlePatterns
  ) {
    return [
      SELECT
        Name,
        Status__c,
        Start__c,
        End__c,
        Keyword__c,
        Product__c,
        Product__r.Name,
        Internal_Summary__c,
        Customer_Subject__c,
        Customer_Wording__c,
        Wording_Approved__c
      FROM PO_Service_Issue__c
      WHERE
        Status__c != :DRAFT
        AND (Id IN :issueIds
        OR Name LIKE :titlePatterns)
      WITH USER_MODE
      ORDER BY Start__c DESC, Name, Id
      LIMIT :MAX_ISSUES
    ];
  }

  private static Match choose(
    String reference,
    List<PO_Service_Issue__c> issues
  ) {
    Match result = new Match();
    if (String.isBlank(reference)) {
      result.errorMessage = 'Which issue is this about? Please give its title.';
      return result;
    }
    Id issueId = toIssueId(reference);
    String title = clean(reference);
    List<PO_Service_Issue__c> exact = new List<PO_Service_Issue__c>();
    List<PO_Service_Issue__c> partial = new List<PO_Service_Issue__c>();
    for (PO_Service_Issue__c issue : issues) {
      if (issue.Id == issueId || issue.Name.equalsIgnoreCase(title)) {
        exact.add(issue);
      } else if (
        isSearchable(reference) && issue.Name.containsIgnoreCase(title)
      ) {
        partial.add(issue);
      }
    }
    List<PO_Service_Issue__c> candidates = exact.isEmpty() ? partial : exact;
    if (candidates.size() == 1) {
      result.record = candidates[0];
    } else if (candidates.isEmpty()) {
      result.errorMessage = 'No service issue with that title was found among those you can see.';
    } else {
      result.errorMessage = describeChoice(candidates);
    }
    return result;
  }

  private static String describeChoice(List<PO_Service_Issue__c> candidates) {
    List<String> options = new List<String>();
    for (Integer i = 0; i < Math.min(candidates.size(), MAX_SUGGESTIONS); i++) {
      options.add(
        candidates[i].Name +
          ' (' +
          candidates[i].Status__c +
          ', started ' +
          PO_Text.formatMoment(candidates[i].Start__c) +
          ', record Id ' +
          candidates[i].Id +
          ')'
      );
    }
    return candidates.size() +
      ' issues match. Which one do you mean? ' +
      String.join(options, '; ') +
      (candidates.size() > MAX_SUGGESTIONS ? '; and others.' : '.');
  }

  private static Id toIssueId(String reference) {
    return PO_Text.toId(reference, PO_Service_Issue__c.SObjectType);
  }

  private static Boolean isSearchable(String reference) {
    return clean(reference).length() >= MINIMUM_NAME_LENGTH;
  }

  private static String clean(String reference) {
    return PO_Text.toLine(reference, 80);
  }
}
