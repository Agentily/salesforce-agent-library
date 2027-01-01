/**
 * Removes text that looks like a password, code or key before it is shown or
 * saved. It works on patterns, so it can miss a secret that looks like ordinary
 * words, and can remove harmless text next to a word such as "password".
 */
public with sharing class IT_SecretFilter {
  public static final String REMOVED = '(removed)';

  private static final String PASS_WORDS = '(?:pass ?words?|passwd|pwd|pass ?code|pin|otp|secret|token|api ?key)';
  private static final String CONNECTOR = '(?:\\s*+(?:\\bis\\b|\\bwas\\b|=|:|->))++\\s*+';
  // "My password is not working" describes a problem. It is not a password.
  private static final String ORDINARY = '(?:not|no|never|now|still|also|being|been|getting|always|already|expired|expiring|wrong|incorrect|invalid|correct|right|fine|ok|okay|locked|blocked|rejected|refused|reset|changed|required|needed|asked|missing|forgotten|lost|working|failing|broken|too|the|a|an|my|in|on|about|only|just|unknown|accepted|unable|out|due|old|new|unavailable|empty|blank|failed|error|page|screen)(?![\\w-])';
  // Codes that describe an error or a product are useful to IT.
  private static final String CODE_WORDS = '(?<!error\\s)(?<!exit\\s)(?<!stop\\s)(?<!status\\s)(?<!product\\s)(?<!zip\\s)\\b(?:codes?|otp|pin|pass ?code)\\b';
  private static final String DIGIT_CODE = '(?<![\\w-])(?:\\d{3}[ -]\\d{3}|\\d{4,8})(?![\\w-])';

  // Each pattern keeps group 1 and removes the rest.
  private static final List<Pattern> PATTERNS = new List<Pattern>{
    // Private keys, and tokens with a well-known start
    Pattern.compile('()-----BEGIN.*?(?:-----END[^-]*-----|$)'),
    Pattern.compile(
      '()\\b(?:gh[opusr]_|github_pat_|glpat-|xox[abprs]-|sk-|eyJ|AKIA)[\\w.-]{10,}'
    ),
    // Disk recovery key: eight groups of six digits
    Pattern.compile('()\\b\\d{6}(?:-\\d{6}){7}\\b'),
    // password "two words"
    Pattern.compile(
      '(?i)(\\b' +
        PASS_WORDS +
        '\\b(?:\\s*+(?:\\bis\\b|\\bwas\\b|\\bto\\b|=|:|->))*+\\s*+)(["\'\u201C\u2018]).{1,100}?["\'\u201D\u2019](?!\\w)'
    ),
    // Phrases of several words, up to the end of the clause
    Pattern.compile(
      '(?i)(\\b(?:pass ?phrase|recovery phrase|seed phrase|recovery key)\\b' +
        CONNECTOR +
        ')(?!' +
        ORDINARY +
        ')[^.,;]+'
    ),
    // password is hunter
    Pattern.compile(
      '(?i)(\\b' +
        PASS_WORDS +
        '\\b' +
        CONNECTOR +
        ')(?!' +
        ORDINARY +
        ')(?!\\(removed)\\S+'
    ),
    // password hunter2, password to Hunter2
    Pattern.compile(
      '(?i)(\\b' +
        PASS_WORDS +
        '\\b\\s++(?:to\\s++)?)(?=\\S*[\\d!@#$%^&*])\\S{4,}'
    ),
    // code 482913, the code I got was 482 913
    Pattern.compile('(?i)(' + CODE_WORDS + '[^.;]{0,40}?)' + DIGIT_CODE),
    // code: AB12-CD34
    Pattern.compile('(?i)(' + CODE_WORDS + CONNECTOR + ')(?=\\S*\\d)\\S+'),
    // 482913 is my code
    Pattern.compile(
      '(?i)()' +
        DIGIT_CODE +
        '(?=\\s+(?:is|was)\\s+(?:my|the)\\s[^.;]{0,20}\\b(?:code|otp|pin)\\b)'
    ),
    // Any long word mixing cases, digits and symbols, except links and emails
    Pattern.compile(
      '()(?<!\\S)(?!\\w+://)(?![\\w.+-]+@[\\w-]+\\.[\\w.]+(?!\\S))(?=\\S*[a-z])(?=\\S*[A-Z])(?=\\S*\\d)(?=\\S*[!@#$%^&*?+=~])\\S{8,}'
    )
  };

  /**
   * Removes anything that looks like a secret.
   * @param text the words to check
   * @return the same words with each secret replaced by REMOVED
   */
  public static String clean(String text) {
    if (String.isBlank(text)) {
      return '';
    }
    String cleaned = text;
    for (Pattern secret : PATTERNS) {
      cleaned = secret.matcher(cleaned).replaceAll('$1(removed)');
    }
    return cleaned;
  }
}
