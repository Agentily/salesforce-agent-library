/**
 * Backs Cancellation_Retention action find_item — target: "apex://CX_FindItem".
 * Lists the verified customer's own items, or finds the one they mean.
 * Read-only. See CX_Requests for the access rules.
 */
public with sharing class CX_FindItem {
  private static final Set<String> ALL_WORDS = new Set<String>{
    'all',
    'everything',
    'everything on the account'
  };

  public class Request {
    @InvocableVariable(
      label='Contact Id'
      description='Verified Contact Id from the session, never from the customer'
      required=true
    )
    public String contactId;
    @InvocableVariable(
      label='Item Name'
      description='Item the customer wants to cancel. Blank returns the list only.'
    )
    public String itemName;
    @InvocableVariable(
      label='Accept Unlisted'
      description='Accept an item that is not on the list, in the customer\'s own words'
    )
    public Boolean acceptUnlisted;
  }

  public class Result {
    @InvocableVariable(
      label='Item List'
      description='Names of the customer\'s items'
    )
    public String itemList;
    @InvocableVariable(
      label='Item Id'
      description='Asset Id. Blank if the item is not on the list.'
    )
    public String itemId;
    @InvocableVariable(
      label='Checked Name'
      description='Name to show and to log'
    )
    public String checkedName;
    @InvocableVariable(
      label='Is Success'
      description='Whether the item is clear enough to continue'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Not Found'
      description='Whether a name was given but did not match one item'
    )
    public Boolean notFound;
    @InvocableVariable(
      label='Has Open Request'
      description='Whether a cancellation of this item is already logged'
    )
    public Boolean hasOpenRequest;
    @InvocableVariable(
      label='Open Request'
      description='Case number of that request'
    )
    public String openRequest;
  }

  /**
   * List the verified customer's items or find the one to cancel.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='CX Find Item'
    description='List the verified customer\'s items or find the one to cancel (read-only)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      out.add(find(req));
    }
    return out;
  }

  private static Result find(Request req) {
    Result res = new Result();
    res.isSuccess = false;
    res.notFound = false;
    res.hasOpenRequest = false;
    res.itemList = 'none on file';
    res.itemId = '';
    res.checkedName = '';
    res.openRequest = '';
    Id contactId = CX_Requests.verifiedContact(req.contactId);
    if (contactId == null) {
      return res;
    }
    Map<String, Asset> items = CX_Requests.items(contactId);
    if (!items.isEmpty()) {
      res.itemList = String.join(new List<String>(items.keySet()), '; ');
    }
    if (String.isBlank(req.itemName)) {
      return res;
    }
    String wanted = req.itemName.trim();
    String label = match(items.keySet(), wanted);
    if (ALL_WORDS.contains(wanted.toLowerCase())) {
      res.checkedName = CX_Requests.EVERYTHING;
    } else if (label != null) {
      res.checkedName = label;
      res.itemId = items.get(label).Id;
    } else if (items.isEmpty() || req.acceptUnlisted == true) {
      // Never block a cancellation because the item is not on file.
      res.checkedName = wanted.normalizeSpace().left(120);
    } else {
      res.notFound = true;
      return res;
    }
    res.isSuccess = true;
    String open = CX_Requests.openRequest(
      contactId,
      CX_Requests.CANCEL,
      String.isBlank(res.itemId) ? null : (Id) res.itemId,
      res.checkedName
    );
    if (open != null) {
      res.hasOpenRequest = true;
      res.openRequest = open;
    }
    return res;
  }

  // An exact name, or the only name that contains the customer's words.
  private static String match(Set<String> labels, String wanted) {
    String partial;
    Integer partialCount = 0;
    for (String label : labels) {
      if (label.equalsIgnoreCase(wanted)) {
        return label;
      }
      if (label.containsIgnoreCase(wanted)) {
        partial = label;
        partialCount++;
      }
    }
    return partialCount == 1 ? partial : null;
  }
}
