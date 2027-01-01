/**
 * Turns the model's ratings of one practice call into checked results. The model
 * proposes a level and a quote for each criterion. This class accepts a quote
 * only if the seller really said it, and does all the counting.
 */
public with sharing class SC_Assessment {
  public static final String SHOWN = 'Shown';
  public static final String PARTLY_SHOWN = 'Partly shown';
  public static final String NOT_SHOWN = 'Not shown';
  private static final Integer MAX_NOTE = 300;
  private static final Integer MAX_LINES_TO_CHECK = 5;

  /** One rating as the model sends it, and as it is kept for the save. */
  public class Rating {
    public String criterion;
    public String level;
    public String quote;
  }

  /** The checked result of one call. */
  public class Outcome {
    /** One rating for each criterion, in playbook order. */
    public List<Rating> ratings = new List<Rating>();
    /** What went well and what to try next. */
    public String strength;
    public String nextStep;
    /** Things the seller said that need checking. */
    public List<String> linesToCheck = new List<String>();
    /** Criteria whose quote was not found in the call. */
    public List<String> unmatched = new List<String>();

    /**
     * Counts the criteria at one level.
     * @param level the level
     * @return how many criteria have it
     */
    public Integer count(String level) {
      Integer total = 0;
      for (Rating rating : ratings) {
        total += rating.level == level ? 1 : 0;
      }
      return total;
    }

    /**
     * Writes the totals.
     * @return one line with the count for each level
     */
    public String describeTotals() {
      return 'Shown ' +
        count(SHOWN) +
        ', partly shown ' +
        count(PARTLY_SHOWN) +
        ', not shown ' +
        count(NOT_SHOWN) +
        ', of ' +
        ratings.size() +
        ' criteria.';
    }
  }

  /**
   * Checks the ratings of one call against the playbook and the log.
   * @param transcript the log written by SC_LogTurn
   * @param ratingsText JSON list with criterion, level and quote
   * @param strength what went well
   * @param nextStep what to try next
   * @param linesToCheck JSON list of quotes, or none
   * @return the checked result
   */
  public static Outcome evaluate(
    String transcript,
    String ratingsText,
    String strength,
    String nextStep,
    String linesToCheck
  ) {
    List<String> spoken = getSellerLines(transcript);
    if (spoken.isEmpty()) {
      throw new SC_Playbook.PracticeException(
        'There are no messages from you in this practice call, so there is nothing to give feedback on.'
      );
    }
    Map<String, Rating> proposed = parseRatings(ratingsText);
    Outcome outcome = new Outcome();
    List<String> missing = new List<String>();
    for (SC_Criterion__mdt criterion : SC_Playbook.getCriteria()) {
      Rating rating = proposed.get(criterion.DeveloperName.toLowerCase());
      if (rating == null) {
        missing.add(criterion.DeveloperName);
      } else {
        addRating(outcome, criterion, rating, spoken);
      }
    }
    if (!missing.isEmpty()) {
      throw new SC_Playbook.PracticeException(
        'Each criterion needs one rating with the level Shown, Partly shown or Not shown. Missing or wrong: ' +
        String.join(missing, ', ')
      );
    }
    outcome.strength = toNote(strength);
    outcome.nextStep = toNote(nextStep);
    for (String line : parseLines(linesToCheck)) {
      if (
        outcome.linesToCheck.size() < MAX_LINES_TO_CHECK &&
        wasSaid(line, spoken)
      ) {
        outcome.linesToCheck.add(line.normalizeSpace());
      }
    }
    return outcome;
  }

  private static void addRating(
    Outcome outcome,
    SC_Criterion__mdt criterion,
    Rating proposed,
    List<String> spoken
  ) {
    Rating checked = new Rating();
    checked.criterion = criterion.DeveloperName;
    checked.level = proposed.level;
    checked.quote = '';
    if (checked.level != NOT_SHOWN) {
      if (wasSaid(proposed.quote, spoken)) {
        checked.quote = proposed.quote.normalizeSpace();
      } else {
        // No evidence, no credit.
        checked.level = NOT_SHOWN;
        outcome.unmatched.add(criterion.DeveloperName);
      }
    }
    outcome.ratings.add(checked);
  }

  private static List<String> getSellerLines(String transcript) {
    List<String> spoken = new List<String>();
    for (String line : SC_Playbook.splitLines(transcript)) {
      if (line.startsWith(SC_LogTurn.SELLER_PREFIX)) {
        spoken.add(' ' + toWords(line.substringAfter(':')) + ' ');
      }
    }
    return spoken;
  }

  /** True if these words, in this order, are in one message of the seller. */
  private static Boolean wasSaid(String quote, List<String> spoken) {
    String words = toWords(quote);
    if (words == '') {
      return false;
    }
    for (String line : spoken) {
      // One word proves little, unless it was the whole message.
      if (
        line.trim() == words ||
        (words.contains(' ') && line.contains(' ' + words + ' '))
      ) {
        return true;
      }
    }
    return false;
  }

  private static String toWords(String text) {
    return (text ?? '')
      .toLowerCase()
      .replaceAll('[^\\p{L}\\p{N}]+', ' ')
      .trim();
  }

  private static Map<String, Rating> parseRatings(String ratingsText) {
    Map<String, Rating> byCriterion = new Map<String, Rating>();
    List<Rating> ratings;
    try {
      ratings = (List<Rating>) JSON.deserialize(
        toJsonList(ratingsText),
        List<Rating>.class
      );
    } catch (JSONException e) {
      throw new SC_Playbook.PracticeException(
        'The ratings could not be read. They must be a JSON list of criterion, level and quote.'
      );
    }
    for (Rating rating : ratings) {
      String level = toLevel(rating?.level);
      if (level != null && String.isNotBlank(rating.criterion)) {
        rating.level = level;
        byCriterion.put(rating.criterion.trim().toLowerCase(), rating);
      }
    }
    return byCriterion;
  }

  private static String toLevel(String value) {
    String wanted = toWords(value);
    for (String level : new List<String>{ SHOWN, PARTLY_SHOWN, NOT_SHOWN }) {
      if (wanted == level.toLowerCase()) {
        return level;
      }
    }
    return null;
  }

  private static List<String> parseLines(String linesText) {
    try {
      List<String> lines = (List<String>) JSON.deserialize(
        toJsonList(linesText),
        List<String>.class
      );
      return lines;
    } catch (JSONException e) {
      return new List<String>();
    }
  }

  /** Keeps only the list, without text or code marks around it. */
  private static String toJsonList(String text) {
    Integer first = (text ?? '').indexOf('[');
    Integer last = (text ?? '').lastIndexOf(']');
    return first >= 0 && last > first ? text.substring(first, last + 1) : '[]';
  }

  private static String toNote(String text) {
    return toWords(text) == '' ||
      toWords(text) == 'none'
      ? 'none'
      : text.normalizeSpace().abbreviate(MAX_NOTE);
  }
}
