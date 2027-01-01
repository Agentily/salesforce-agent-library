/**
 * Finds the open opportunity a seller means, with the seller's own access.
 */
public with sharing class QB_Deals {
  public static final String TRY_LATER = 'This could not be done right now. You may not have access to everything it needs.';
  private static final Integer MAX_CHOICES = 8;

  /** Carries a message that is safe to show to the seller. */
  public class QuoteException extends Exception {
  }

  /**
   * Finds one open opportunity.
   * @param text Name, account name or Id
   * @return The opportunity
   * @throws QuoteException when none, or more than one, matches
   */
  public static Opportunity find(String text) {
    String wanted = withoutLabel(tidy(text));
    String searchable = wanted.replace('%', '').trim();
    if (searchable.length() < 2) {
      throw new QuoteException('Say which deal the quote is for.');
    }
    Id wantedId = toOpportunityId(wanted);
    String pattern = '%' + searchable.replace('_', '\\_') + '%';
    List<Opportunity> found = [
      SELECT Name, Account.Name, StageName, CloseDate, IsClosed, Pricebook2Id
      FROM Opportunity
      WHERE
        Id = :wantedId
        OR (Name LIKE :pattern
        AND IsClosed = FALSE)
        OR (Account.Name LIKE :pattern
        AND IsClosed = FALSE)
      WITH USER_MODE
      ORDER BY CloseDate, Name
      LIMIT 50
    ];
    List<Opportunity> exact = new List<Opportunity>();
    for (Opportunity deal : found) {
      if (
        deal.Id == wantedId ||
        deal.Name.equalsIgnoreCase(wanted) ||
        deal.Name.equalsIgnoreCase(tidy(text))
      ) {
        exact.add(deal);
      }
    }
    List<Opportunity> matches = exact.isEmpty() ? found : exact;
    if (matches.isEmpty()) {
      throw new QuoteException('No open deal matching that was found.');
    }
    if (matches.size() > 1) {
      throw new QuoteException(describeChoices(matches));
    }
    if (matches[0].IsClosed) {
      throw new QuoteException(
        'That deal is closed, so no quote can be added.'
      );
    }
    return matches[0];
  }

  /**
   * Names a deal.
   * @param deal Opportunity from find()
   * @return Name and account
   */
  public static String label(Opportunity deal) {
    return deal.Name +
      (deal.Account?.Name == null ? '' : ' (' + deal.Account.Name + ')');
  }

  /**
   * Removes line breaks and double spaces.
   * @param raw Any text, or null
   * @return Clean text, never null
   */
  public static String tidy(String raw) {
    return raw == null ? '' : raw.replaceAll('\\s+', ' ').trim();
  }

  /** Accepts a deal the way label() and the list of choices write it. */
  private static String withoutLabel(String text) {
    Matcher idInText = Pattern.compile('\\[Id (\\w{18})\\]').matcher(text);
    return idInText.find()
      ? idInText.group(1)
      : text.replaceFirst('^(.+?) \\([^()]+\\)$', '$1');
  }

  private static Id toOpportunityId(String text) {
    try {
      Id parsed = Id.valueOf(text);
      return parsed.getSObjectType() == Opportunity.SObjectType ? parsed : null;
    } catch (Exception e) {
      return null;
    }
  }

  private static String describeChoices(List<Opportunity> deals) {
    List<String> lines = new List<String>{ 'More than one open deal matches:' };
    for (Opportunity deal : deals) {
      if (lines.size() <= MAX_CHOICES) {
        lines.add(
          lines.size() +
            '. ' +
            label(deal) +
            ', closes ' +
            QB_Prices.formatDate(deal.CloseDate) +
            ' [Id ' +
            deal.Id +
            ']'
        );
      }
    }
    if (deals.size() > MAX_CHOICES) {
      lines.add('There are more. Ask for the full name.');
    }
    return String.join(lines, '\n');
  }
}
