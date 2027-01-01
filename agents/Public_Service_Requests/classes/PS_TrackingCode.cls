/**
 * The secret a resident needs, with the reference, to see a status.
 *
 * A code has 16 characters from a set of 32, so 80 random bits. Only a salted
 * hash is stored. Nobody, staff included, can read the code back.
 */
public with sharing class PS_TrackingCode {
  // No I, L, O or U, so a code is easy to copy by hand.
  private static final String ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  private static final Integer CODE_LENGTH = 16;
  private static final Integer GROUP_LENGTH = 4;

  /**
   * Makes a new random code.
   * @return Four groups of four characters
   */
  public static String generate() {
    String hexText = EncodingUtil.convertToHex(Crypto.generateAesKey(128));
    List<String> groups = new List<String>();
    String current = '';
    for (Integer i = 0; i < CODE_LENGTH; i++) {
      Integer value =
        '0123456789abcdef'.indexOf(hexText.substring(i * 2, i * 2 + 1)) * 16 +
        '0123456789abcdef'.indexOf(hexText.substring(i * 2 + 1, i * 2 + 2));
      Integer position = Math.mod(value, ALPHABET.length());
      current += ALPHABET.substring(position, position + 1);
      if (current.length() == GROUP_LENGTH) {
        groups.add(current);
        current = '';
      }
    }
    return String.join(groups, '-');
  }

  /**
   * Hashes a new code for storage.
   * @param code Code to hash
   * @return A random salt and the hash
   */
  public static String toStoredHash(String code) {
    String salt = EncodingUtil.convertToHex(Crypto.generateAesKey(128));
    return salt + '$' + digest(salt, normalize(code));
  }

  /**
   * Tests a code against a stored hash.
   * @param code Code as the visitor typed it
   * @param storedHash Salt and hash from the case
   * @return Whether the code is right
   */
  public static Boolean matches(String code, String storedHash) {
    String normalized = normalize(code);
    List<String> parts = (storedHash ?? '').split('\\$');
    return normalized.length() == CODE_LENGTH &&
      parts.size() == 2 &&
      digest(parts[0], normalized).equals(parts[1]);
  }

  /**
   * Removes spaces and dashes, and reads look-alike letters as digits.
   * @param code Code as typed
   * @return Upper-case code without separators
   */
  private static String normalize(String code) {
    return (code ?? '')
      .toUpperCase()
      .replaceAll('[^0-9A-Z]', '')
      .replace('O', '0')
      .replace('I', '1')
      .replace('L', '1');
  }

  private static String digest(String salt, String normalized) {
    return EncodingUtil.convertToHex(
      Crypto.generateDigest('SHA-256', Blob.valueOf(salt + normalized))
    );
  }
}
