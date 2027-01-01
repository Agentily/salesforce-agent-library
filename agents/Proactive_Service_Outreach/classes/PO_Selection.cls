/**
 * Turns what a user says about customers into customers from a list: "all", list
 * numbers such as "2" or "1-10", and names, separated by semicolons or commas.
 */
public with sharing class PO_Selection {
  private static final String EVERYONE = 'all';
  private static final String NOBODY = 'none';
  private static final Integer MINIMUM_NAME_LENGTH = 2;
  private static final Integer MAX_LABEL_LENGTH = 60;

  /**
   * Picks the customers to include.
   * @param customers The full list, in the order the user saw
   * @param included Who to include; blank means everyone
   * @param leftOut Who to leave out; blank means nobody
   * @return The chosen customers, in list order
   * @throws PO_Text.OutreachException if a number or name does not fit one customer
   */
  public static List<PO_Findings.Customer> choose(
    List<PO_Findings.Customer> customers,
    String included,
    String leftOut
  ) {
    List<String> includedParts = split(included);
    Set<Integer> chosen = includedParts.isEmpty()
      ? getRange(1, customers.size())
      : resolve(customers, includedParts);
    chosen.removeAll(resolve(customers, split(leftOut)));
    List<PO_Findings.Customer> result = new List<PO_Findings.Customer>();
    for (Integer i = 0; i < customers.size(); i++) {
      if (chosen.contains(i + 1)) {
        result.add(customers[i]);
      }
    }
    return result;
  }

  private static List<String> split(String text) {
    List<String> parts = new List<String>();
    for (String part : (text ?? '').split('[;,\\n]')) {
      String cleaned = part.normalizeSpace().removeStart('#');
      if (cleaned != '' && !cleaned.equalsIgnoreCase(NOBODY)) {
        parts.add(cleaned);
      }
    }
    return parts;
  }

  private static Set<Integer> resolve(
    List<PO_Findings.Customer> customers,
    List<String> parts
  ) {
    Set<Integer> numbers = new Set<Integer>();
    for (String part : parts) {
      if (part.equalsIgnoreCase(EVERYONE)) {
        numbers.addAll(getRange(1, customers.size()));
      } else if (Pattern.matches('\\d{1,5}( ?- ?\\d{1,5})?', part)) {
        List<String> limits = part.deleteWhitespace().split('-');
        numbers.addAll(
          checkRange(
            Integer.valueOf(limits[0]),
            Integer.valueOf(limits[limits.size() - 1]),
            customers.size()
          )
        );
      } else {
        numbers.add(findByName(customers, part));
      }
    }
    return numbers;
  }

  private static Set<Integer> checkRange(
    Integer first,
    Integer last,
    Integer size
  ) {
    if (first < 1 || last > size || first > last) {
      throw new PO_Text.OutreachException(
        'The list has numbers 1 to ' +
          size +
          '. Please choose from those, or give names.'
      );
    }
    return getRange(first, last);
  }

  private static Set<Integer> getRange(Integer first, Integer last) {
    Set<Integer> numbers = new Set<Integer>();
    for (Integer i = first; i <= last; i++) {
      numbers.add(i);
    }
    return numbers;
  }

  private static Integer findByName(
    List<PO_Findings.Customer> customers,
    String name
  ) {
    List<Integer> exact = new List<Integer>();
    List<Integer> partial = new List<Integer>();
    for (Integer i = 0; i < customers.size(); i++) {
      if (
        customers[i].name.equalsIgnoreCase(name) ||
        customers[i].getLabel().equalsIgnoreCase(name)
      ) {
        exact.add(i + 1);
      } else if (
        name.length() >= MINIMUM_NAME_LENGTH &&
        customers[i].getLabel().containsIgnoreCase(name)
      ) {
        partial.add(i + 1);
      }
    }
    List<Integer> found = exact.isEmpty() ? partial : exact;
    String shownName = '"' + PO_Text.toLine(name, MAX_LABEL_LENGTH) + '"';
    if (found.isEmpty()) {
      throw new PO_Text.OutreachException(
        shownName +
        ' is not in the list of affected customers that you can see. Only customers in that list can get an update.'
      );
    }
    if (found.size() > 1) {
      throw new PO_Text.OutreachException(
        shownName +
        ' fits more than one customer in the list. Please give the list number.'
      );
    }
    return found[0];
  }
}
