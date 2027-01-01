/**
 * Backs Public_Service_Requests action screen_message: target "apex://PS_ScreenMessage".
 * Looks for the configured danger words before the model reads the message, so the
 * emergency advice does not depend on the model. Reads settings only.
 */
public with sharing class PS_ScreenMessage {
  @TestVisible
  private static final String DEFAULT_ADVICE = 'If anyone is in danger, contact your local emergency services straight away.';

  /** Input of the action. */
  public class Request {
    @InvocableVariable(
      label='Message Text'
      description='The latest message, exactly as the visitor typed it'
    )
    public String messageText;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Danger Found'
      description='Whether the message has configured danger words'
    )
    public Boolean dangerFound = false;
    @InvocableVariable(
      label='Emergency Text'
      description='The approved emergency advice, to show word for word'
    )
    public String emergencyText = DEFAULT_ADVICE;
    @InvocableVariable(
      label='Other Contact Text'
      description='Other ways to reach the organisation. Blank if none are set.'
    )
    public String otherContactText = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the message could be checked'
    )
    public Boolean isSuccess = true;
    @InvocableVariable(
      label='Error Message'
      description='Why the message could not be checked'
    )
    public String errorMessage = '';
  }

  /**
   * Looks for danger words.
   * @param requests The latest messages
   * @return Whether each has danger words, and the approved wording
   */
  @InvocableMethod(
    label='Screen Message'
    description='Find configured danger words in a message, and get the emergency advice'
  )
  public static List<Result> execute(List<Request> requests) {
    PS_Setting__mdt setting = PS_Rules.setting;
    List<List<String>> dangerLines = readDangerLines(setting.Danger_Words__c);
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      result.dangerFound = hasDanger(
        simplify(request.messageText),
        dangerLines
      );
      if (String.isNotBlank(setting.Emergency_Text__c)) {
        result.emergencyText = setting.Emergency_Text__c.trim();
      }
      result.otherContactText = (setting.Other_Contact_Text__c ?? '').trim();
      results.add(result);
    }
    return results;
  }

  /** One list per line of the setting: all its terms must be in the message. */
  private static List<List<String>> readDangerLines(String dangerWords) {
    List<List<String>> dangerLines = new List<List<String>>();
    for (String line : (dangerWords ?? '').split('\n')) {
      List<String> terms = new List<String>();
      for (String term : line.split('\\+')) {
        if (simplify(term) != ' ') {
          terms.add(simplify(term).removeEnd(' '));
        }
      }
      if (!terms.isEmpty()) {
        dangerLines.add(terms);
      }
    }
    return dangerLines;
  }

  private static Boolean hasDanger(
    String message,
    List<List<String>> dangerLines
  ) {
    for (List<String> terms : dangerLines) {
      Boolean allFound = true;
      for (String term : terms) {
        // The leading space means that a term matches from the start of a word.
        allFound = allFound && message.contains(term);
      }
      if (allFound) {
        return true;
      }
    }
    return false;
  }

  /** Lower-case words with one space before, between and after them. */
  private static String simplify(String value) {
    return (' ' +
      (value ?? '').toLowerCase() +
      ' ')
      .replaceAll('[\'’]', '')
      .replaceAll('[^\\p{L}\\p{N}]+', ' ');
  }
}
