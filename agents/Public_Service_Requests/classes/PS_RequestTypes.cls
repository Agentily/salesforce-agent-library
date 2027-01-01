/**
 * The request types an administrator has set up, and what each one needs.
 */
public with sharing class PS_RequestTypes {
  private static final Integer MAX_TYPES = 50;

  @TestVisible
  private static List<PS_Request_Type__mdt> activeTypes {
    get {
      if (activeTypes == null) {
        activeTypes = PS_SystemAccess.getActiveTypes(MAX_TYPES);
      }
      return activeTypes;
    }
    set;
  }

  /**
   * Finds a type by its name, ignoring case.
   * @param typeName Label or developer name
   * @return The active type, or null
   */
  public static PS_Request_Type__mdt find(String typeName) {
    String wanted = PS_Rules.tidy(typeName);
    for (PS_Request_Type__mdt requestType : activeTypes) {
      if (
        wanted != '' &&
        (requestType.MasterLabel.equalsIgnoreCase(wanted) ||
        requestType.DeveloperName.equalsIgnoreCase(wanted))
      ) {
        return requestType;
      }
    }
    return null;
  }

  /**
   * Lists the type names.
   * @return Labels, separated by commas
   */
  public static String listNames() {
    List<String> names = new List<String>();
    for (PS_Request_Type__mdt requestType : activeTypes) {
      names.add(requestType.MasterLabel);
    }
    return String.join(names, ', ');
  }

  /**
   * Describes every type for the agent.
   * @return One block per type: what it covers, what it needs and its target
   */
  public static String describeAll() {
    List<String> blocks = new List<String>();
    for (PS_Request_Type__mdt requestType : activeTypes) {
      List<String> lines = new List<String>{ '- ' + requestType.MasterLabel };
      if (String.isNotBlank(requestType.Covers__c)) {
        lines.add('Covers: ' + requestType.Covers__c);
      }
      if (String.isNotBlank(requestType.Location_Question__c)) {
        lines.add('location: ' + requestType.Location_Question__c);
      }
      for (Integer position = 1; position <= 3; position++) {
        if (getDetailLabel(requestType, position) != '') {
          lines.add(
            'detail' +
              position +
              ': ' +
              getDetailQuestion(requestType, position)
          );
        }
      }
      lines.add(describeTarget(requestType));
      blocks.add(String.join(lines, '\n  '));
    }
    return String.join(blocks, '\n');
  }

  /**
   * States the configured target as a target.
   * @param requestType A type, or null
   * @return One sentence. It never holds a date.
   */
  public static String describeTarget(PS_Request_Type__mdt requestType) {
    Integer days = requestType?.Target_Working_Days__c?.intValue() ?? 0;
    if (days < 1) {
      return 'There is no target time for this type of request.';
    }
    return (requestType.Is_Sample__c ? 'Sample target' : 'Target') +
      ': we aim to respond within ' +
      days +
      (days == 1 ? ' working day' : ' working days') +
      '. This is a target, not a promise.';
  }

  /**
   * Gets the name of an extra detail.
   * @param requestType The type
   * @param position 1, 2 or 3
   * @return Its name, or blank when the type has no such detail
   */
  public static String getDetailLabel(
    PS_Request_Type__mdt requestType,
    Integer position
  ) {
    return ((String) requestType.get('Detail_' + position + '_Label__c') ?? '')
      .trim();
  }

  /**
   * Gets the question for an extra detail.
   * @param requestType The type
   * @param position 1, 2 or 3
   * @return The question, or the name when no question was set
   */
  public static String getDetailQuestion(
    PS_Request_Type__mdt requestType,
    Integer position
  ) {
    String question = (String) requestType.get(
      'Detail_' + position + '_Question__c'
    );
    return String.isBlank(question)
      ? getDetailLabel(requestType, position)
      : question.trim();
  }
}
