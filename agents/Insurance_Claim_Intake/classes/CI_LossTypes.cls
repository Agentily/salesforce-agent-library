/** The types of loss and their document lists, from the Claim Loss Type custom metadata. Read-only. */
public with sharing class CI_LossTypes {
  public static final String NO_LIST = 'No document list is set up for this. A person will say what is needed.';

  @TestVisible
  private static List<CI_Loss_Type__mdt> types;

  /**
   * Gives the types of loss that can be reported.
   * @return Active types in the admin's order
   */
  public static List<CI_Loss_Type__mdt> getActive() {
    if (types == null) {
      // A query, because getAll() cuts long text to 255 characters.
      types = [
        SELECT MasterLabel, Documents__c
        FROM CI_Loss_Type__mdt
        WHERE Is_Active__c = TRUE
        WITH SYSTEM_MODE
        ORDER BY Sort_Order__c NULLS LAST, MasterLabel
        LIMIT 100
      ];
    }
    return types;
  }

  /**
   * Finds one type by its name.
   * @param label Name from the agent, in any case
   * @return The type, or null
   */
  public static CI_Loss_Type__mdt find(String label) {
    String wanted = CI_TextRules.clean(label);
    for (CI_Loss_Type__mdt lossType : getActive()) {
      if (lossType.MasterLabel.equalsIgnoreCase(wanted)) {
        return lossType;
      }
    }
    return null;
  }

  /**
   * Names every type.
   * @return For example "Theft, Fire, Other"
   */
  public static String getNames() {
    List<String> names = new List<String>();
    for (CI_Loss_Type__mdt lossType : getActive()) {
      names.add(lossType.MasterLabel);
    }
    return String.join(names, ', ');
  }

  /**
   * Gives the document list of one type.
   * @param label Name of the type
   * @return One document on each line, or a sentence that there is no list
   */
  public static String getDocuments(String label) {
    List<String> lines = new List<String>();
    for (String line : (find(label)?.Documents__c ?? '').split('\n')) {
      if (String.isNotBlank(line)) {
        lines.add('- ' + line.trim());
      }
    }
    return lines.isEmpty() ? NO_LIST : String.join(lines, '\n');
  }

  /**
   * Gives every document list.
   * @return Each type with its documents
   */
  public static String getAllDocuments() {
    List<String> blocks = new List<String>();
    for (CI_Loss_Type__mdt lossType : getActive()) {
      blocks.add(
        lossType.MasterLabel + ':\n' + getDocuments(lossType.MasterLabel)
      );
    }
    return blocks.isEmpty() ? NO_LIST : String.join(blocks, '\n');
  }
}
