/** Turns what a partner typed into a plain web domain, and compares domains. */
public with sharing class DR_Domains {
  private static final Set<String> NO_DOMAIN = new Set<String>{
    'none',
    'no website',
    'no domain',
    'n/a'
  };
  private static final Integer MAX_LENGTH = 253;
  // Labels of letters, digits and hyphens, and an ending that is not a number.
  private static final String VALID = '([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+(xn--[a-z0-9-]{2,59}|[a-z]{2,63})';

  /**
   * Strips protocol, sign-in name, port, path, www and case from a web address.
   * @param value Web address, domain or email address as typed
   * @return Text that may be a domain. It is not checked.
   */
  public static String strip(String value) {
    return (value ?? '')
      .trim()
      .toLowerCase()
      .replaceFirst('^[a-z][a-z0-9+.-]*:/*', '')
      .replaceFirst('^/+', '')
      .replaceFirst('[/?#\\\\].*$', '')
      .replaceFirst('^.*@', '')
      .replaceFirst(':\\d*$', '')
      .replaceFirst('\\.+$', '')
      .replaceFirst('^(www\\d?\\.)+(?=[^.]+\\.)', '');
  }

  /**
   * Gives the customer's own domain.
   * @param value Web address as typed, or "none" if the customer has none
   * @return The domain, or null for "none". Refuses anything that does not identify one customer.
   */
  public static String toCustomerDomain(String value) {
    if (NO_DOMAIN.contains((value ?? '').trim().toLowerCase())) {
      return null;
    }
    String domain = strip(value);
    if (domain.length() > MAX_LENGTH || !Pattern.matches(VALID, domain)) {
      throw new DR_Rules.RefusalException(
        'The customer\'s web domain does not look right. Give the address of its website, or say that the customer has no website.'
      );
    }
    if (DR_Rules.getSharedDomains().contains(domain)) {
      throw new DR_Rules.RefusalException(
        toReadable(domain) +
        ' is used by many people or companies, so it does not identify the customer. Give the customer\'s own web domain, or say that the customer has no website.'
      );
    }
    return domain;
  }

  /**
   * Writes a domain so that it can be read in a chat. Agentforce replaces web
   * addresses in replies with "URL_Redacted", and then the partner could not check it.
   * @param domain A domain
   * @return For example example[.]com
   */
  public static String toReadable(String domain) {
    return domain.replace('.', '[.]');
  }

  /**
   * Finds the widest domain that still belongs to one customer.
   * @param domain A customer domain, for example shop.example.co.uk
   * @return For example example.co.uk, as far as the shared domains in the settings tell
   */
  public static String getRoot(String domain) {
    Set<String> sharedDomains = DR_Rules.getSharedDomains();
    String root = domain;
    String parent = domain.substringAfter('.');
    while (parent.contains('.') && !sharedDomains.contains(parent)) {
      root = parent;
      parent = parent.substringAfter('.');
    }
    return root;
  }

  /**
   * Tells whether two domains are the same, or one is inside the other.
   * @param first A domain
   * @param second A domain
   * @return True for example.com and shop.example.com, false for example.com and myexample.com
   */
  public static Boolean areRelated(String first, String second) {
    if (String.isBlank(first) || String.isBlank(second)) {
      return false;
    }
    return first == second ||
      first.endsWith('.' + second) ||
      second.endsWith('.' + first);
  }
}
