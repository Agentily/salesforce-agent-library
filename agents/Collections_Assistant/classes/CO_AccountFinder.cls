/**
 * Finds the account a user means, from its name or record Id. Never guesses:
 * if more than one account fits, it returns the choices as the reason.
 */
public with sharing class CO_AccountFinder {
  private static final Integer MAX_CHOICES = 5;
  private static final Integer MAX_MATCHES = 2000;
  private static final Integer MIN_LENGTH = 2;
  /** Record Ids of accounts start with this in every org. */
  private static final String ACCOUNT_KEY_PREFIX = '001';

  /** The account found, or why there is none. */
  public class Match {
    public Account record;
    public String errorMessage = '';
  }

  /**
   * Finds one account for each reference.
   * @param references Account names, parts of names, or record Ids
   * @return One match for each reference, in the same order
   */
  public static List<Match> find(List<String> references) {
    Set<Id> accountIds = new Set<Id>();
    Set<String> exactNames = new Set<String>();
    Set<String> namePatterns = new Set<String>();
    for (String reference : references) {
      String wanted = clean(reference);
      if (isAccountId(wanted)) {
        accountIds.add((Id) wanted);
      } else if (wanted.length() >= MIN_LENGTH) {
        exactNames.add(wanted);
        namePatterns.add('%' + escapeWildcards(wanted) + '%');
      }
    }
    // Exact matches are read apart, so that the limit can't cut them off.
    Map<Id, Account> candidatesById = new Map<Id, Account>(
      [
        SELECT Id, Name
        FROM Account
        WHERE Id IN :accountIds OR Name IN :exactNames
        WITH USER_MODE
        ORDER BY Name, Id
        LIMIT :MAX_MATCHES
      ]
    );
    if (!namePatterns.isEmpty()) {
      candidatesById.putAll(
        [
          SELECT Id, Name
          FROM Account
          WHERE Name LIKE :namePatterns
          WITH USER_MODE
          ORDER BY Name, Id
          LIMIT :MAX_MATCHES
        ]
      );
    }
    List<Match> matches = new List<Match>();
    for (String reference : references) {
      matches.add(choose(clean(reference), candidatesById));
    }
    return matches;
  }

  private static Match choose(String wanted, Map<Id, Account> candidatesById) {
    Match result = new Match();
    if (wanted.length() < MIN_LENGTH) {
      result.errorMessage = 'Which account? Give its name or record Id.';
      return result;
    }
    if (isAccountId(wanted)) {
      result.record = candidatesById.get((Id) wanted);
      result.errorMessage = result.record == null ? notFound() : '';
      return result;
    }
    List<Account> exact = new List<Account>();
    List<Account> partial = new List<Account>();
    for (Account candidate : candidatesById.values()) {
      if (candidate.Name.equalsIgnoreCase(wanted)) {
        exact.add(candidate);
      } else if (candidate.Name.containsIgnoreCase(wanted)) {
        partial.add(candidate);
      }
    }
    List<Account> fitting = exact.isEmpty() ? partial : exact;
    if (fitting.size() == 1) {
      result.record = fitting[0];
    } else {
      result.errorMessage = fitting.isEmpty()
        ? notFound()
        : describeChoices(fitting);
    }
    return result;
  }

  private static String describeChoices(List<Account> accounts) {
    List<String> choices = new List<String>();
    for (Integer i = 0; i < Math.min(MAX_CHOICES, accounts.size()); i++) {
      choices.add(accounts[i].Name + ' (' + accounts[i].Id + ')');
    }
    return 'More than one account fits: ' +
      String.join(choices, ', ') +
      (accounts.size() > MAX_CHOICES ? ' and others' : '') +
      '. Which one? Give the full name or the record Id.';
  }

  private static String notFound() {
    return 'No account with that name or Id was found among those you can see.';
  }

  private static String clean(String reference) {
    return (reference ?? '').normalizeSpace();
  }

  private static Boolean isAccountId(String value) {
    return value.startsWith(ACCOUNT_KEY_PREFIX) && value instanceof Id;
  }

  private static String escapeWildcards(String value) {
    return value.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_');
  }
}
