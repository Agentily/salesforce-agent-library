/**
 * One request on its way from the conversation to a case. The same checks run when
 * it is shown to the resident and again when it is saved.
 */
public with sharing class PS_ServiceRequest {
  private static final Integer MAX_LOCATION = 200;
  private static final Integer MAX_PROBLEM = 500;
  private static final Integer MAX_DETAIL = 200;
  private static final Integer MAX_MATCH_KEY = 255;
  private static final Map<String, String> SHORT_FORMS = new Map<String, String>{
    'street' => 'st',
    'road' => 'rd',
    'avenue' => 'ave',
    'lane' => 'ln',
    'drive' => 'dr',
    'square' => 'sq'
  };
  // Words that say nothing about which place is meant.
  private static final Set<String> FILLER_WORDS = new Set<String>{
    'a',
    'at',
    'by',
    'in',
    'just',
    'near',
    'next',
    'number',
    'of',
    'on',
    'opposite',
    'outside',
    'the',
    'to'
  };

  public String typeName;
  public String location;
  public String problem;
  public List<String> details = new List<String>();
  public String reporterName;
  public String reporterEmail;
  public String reporterPhone;
  /** Random key made when the details were checked, so one yes saves one case. */
  public String submissionKey;

  private transient PS_Request_Type__mdt requestType;

  /**
   * Reads a draft that toDraft() made.
   * @param draft Draft kept by the script
   * @return The request. Run check() before using it.
   * @throws PS_Rules.VisitorException when the draft cannot be read
   */
  public static PS_ServiceRequest fromDraft(String draft) {
    try {
      PS_ServiceRequest request = (PS_ServiceRequest) JSON.deserialize(
        draft ?? '',
        PS_ServiceRequest.class
      );
      if (String.isNotBlank(request?.submissionKey)) {
        return request;
      }
    } catch (Exception unreadable) {
      PS_Rules.logProblem('PS_ServiceRequest', unreadable);
    }
    throw new PS_Rules.VisitorException(
      'The details need to be shown and agreed to first. Nothing was saved.'
    );
  }

  /**
   * Writes the checked request as text for the script to keep.
   * @return The draft, with a new submission key
   */
  public String toDraft() {
    submissionKey = EncodingUtil.convertToHex(Crypto.generateAesKey(256));
    return JSON.serialize(this);
  }

  /**
   * Checks and tidies everything that was given. Missing details are not an error.
   * @throws PS_Rules.VisitorException when something cannot be accepted
   */
  public void check() {
    requestType = PS_RequestTypes.find(typeName);
    if (requestType == null) {
      throw new PS_Rules.VisitorException(
        'Please choose one of these: ' + PS_RequestTypes.listNames() + '.'
      );
    }
    typeName = requestType.MasterLabel;
    location = needsLocation()
      ? PS_Rules.checkText(location, 'Where', MAX_LOCATION)
      : '';
    problem = PS_Rules.checkText(problem, 'What is wrong', MAX_PROBLEM);
    List<String> checkedDetails = new List<String>();
    for (Integer position = 1; position <= 3; position++) {
      String label = PS_RequestTypes.getDetailLabel(requestType, position);
      String given = details != null &&
        details.size() >= position
        ? details[position - 1]
        : '';
      checkedDetails.add(
        label == '' ? '' : PS_Rules.checkText(given, label, MAX_DETAIL)
      );
    }
    details = checkedDetails;
    reporterName = PS_Rules.checkName(reporterName);
    reporterEmail = PS_Rules.checkEmail(reporterEmail);
    reporterPhone = PS_Rules.checkPhone(reporterPhone);
  }

  /**
   * Lists the questions that still need an answer for this type.
   * @return Questions in the order to ask them. Empty when nothing is missing.
   */
  public List<String> getMissing() {
    List<String> questions = new List<String>();
    if (needsLocation() && location == '') {
      questions.add(requestType.Location_Question__c.trim());
    }
    if (problem == '') {
      questions.add('What is wrong?');
    }
    for (Integer position = 1; position <= 3; position++) {
      if (
        PS_RequestTypes.getDetailLabel(requestType, position) != '' &&
        details[position - 1] == ''
      ) {
        questions.add(PS_RequestTypes.getDetailQuestion(requestType, position));
      }
    }
    return questions;
  }

  /**
   * Lists what was reported, one line each, without contact details.
   * @return What is saved as the case description
   */
  public String describeProblem() {
    List<String> lines = new List<String>{ 'Type: ' + typeName };
    addLine(lines, 'Where', location);
    addLine(lines, 'What is wrong', problem);
    for (Integer position = 1; position <= 3; position++) {
      addLine(
        lines,
        PS_RequestTypes.getDetailLabel(requestType, position),
        details[position - 1]
      );
    }
    return String.join(lines, '\n');
  }

  /**
   * Lists everything that will be saved.
   * @return What the resident is asked to agree to
   */
  public String summarize() {
    List<String> lines = new List<String>{ describeProblem() };
    addLine(lines, 'Your name', reporterName);
    addLine(lines, 'Your email', reporterEmail);
    addLine(lines, 'Your phone', reporterPhone);
    if (lines.size() == 1) {
      lines.add('Your contact details: none given (they are optional)');
    }
    return String.join(lines, '\n');
  }

  /**
   * Describes type and place so that two reports of one problem compare as equal.
   * @return The key, or null when this type does not mention duplicates
   */
  public String getMatchKey() {
    if (!requestType.Mention_Duplicates__c || String.isBlank(location)) {
      return null;
    }
    Set<String> words = new Set<String>();
    for (
      String word : location.toLowerCase()
        .replaceAll('[\'’]', '')
        .split('[^\\p{L}\\p{N}]+')
    ) {
      if (word != '' && !FILLER_WORDS.contains(word)) {
        words.add(SHORT_FORMS.get(word) ?? word);
      }
    }
    if (words.isEmpty()) {
      return null;
    }
    List<String> sorted = new List<String>(words);
    sorted.sort();
    return (requestType.DeveloperName +
      '|' +
      String.join(sorted, ' '))
      .left(MAX_MATCH_KEY);
  }

  /**
   * States the target for this type.
   * @return One sentence without a date
   */
  public String describeTarget() {
    return PS_RequestTypes.describeTarget(requestType);
  }

  private Boolean needsLocation() {
    return String.isNotBlank(requestType.Location_Question__c);
  }

  private static void addLine(List<String> lines, String label, String value) {
    if (String.isNotBlank(value)) {
      lines.add(label + ': ' + value);
    }
  }
}
