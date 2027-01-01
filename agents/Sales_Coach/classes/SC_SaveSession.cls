/**
 * Backs the save_session action. Saves a confirmed practice session for the
 * signed-in seller. Applies every rule again, and saves only what was shown.
 */
public with sharing class SC_SaveSession {
  private static final String NOT_SAVED = 'The practice session was not saved. ';
  private static final String ALREADY_SAVED = 'It is already saved.';

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What was saved, to repeat to the seller'
    )
    public String message = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the session was saved'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the session was not saved'
    )
    public String errorMessage = '';
  }

  /**
   * Saves confirmed sessions.
   * @param requests the assessed calls and the text the seller agreed to
   * @return one result per request, in the same order
   */
  @InvocableMethod(
    label='SC Save Session'
    description='Save a practice session after the seller has agreed'
  )
  public static List<Result> execute(List<SC_PracticeRecord> requests) {
    List<Result> results = new List<Result>();
    List<SC_Practice_Session__c> records = new List<SC_Practice_Session__c>();
    List<Result> savedResults = new List<Result>();
    Set<String> usedKeys = new Set<String>();
    for (SC_PracticeRecord request : requests) {
      usedKeys.add(request.practiceId?.trim());
    }
    String accessError = '';
    try {
      usedKeys = SC_OwnSessions.getSavedKeys(usedKeys);
    } catch (SC_Playbook.PracticeException e) {
      accessError = e.getMessage();
    }
    for (SC_PracticeRecord request : requests) {
      Result result = new Result();
      results.add(result);
      try {
        if (accessError != '') {
          throw new SC_Playbook.PracticeException(accessError);
        }
        records.add(getRecord(request, usedKeys));
        savedResults.add(result);
      } catch (SC_Playbook.PracticeException e) {
        result.errorMessage = NOT_SAVED + e.getMessage();
      }
    }
    insertAll(records, savedResults);
    return results;
  }

  private static SC_Practice_Session__c getRecord(
    SC_PracticeRecord request,
    Set<String> usedKeys
  ) {
    SC_SessionBuilder.Draft draft = SC_SessionBuilder.build(request);
    if (usedKeys.contains(draft.record.Save_Key__c)) {
      throw new SC_Playbook.PracticeException(ALREADY_SAVED);
    }
    if (draft.proposal != request.confirmedProposal) {
      throw new SC_Playbook.PracticeException(
        'The details have changed since you agreed. Please look at them again.'
      );
    }
    usedKeys.add(draft.record.Save_Key__c);
    return draft.record;
  }

  private static void insertAll(
    List<SC_Practice_Session__c> records,
    List<Result> results
  ) {
    List<Database.SaveResult> saved;
    try {
      saved = Database.insert(records, false, AccessLevel.USER_MODE);
    } catch (DmlException e) {
      for (Result result : results) {
        result.errorMessage = NOT_SAVED + SC_Playbook.NO_ACCESS;
      }
      return;
    }
    for (Integer i = 0; i < saved.size(); i++) {
      if (saved[i].isSuccess()) {
        results[i].isSuccess = true;
        results[i].message =
          'Saved your practice session: ' +
          records[i].Scenario__c +
          ', ' +
          SC_OwnSessions.formatDay(records[i].Practised_On__c) +
          '. Ask for your progress at any time to see it.';
      } else {
        results[i].errorMessage =
          NOT_SAVED +
          (saved[i].getErrors()[0].getStatusCode() == StatusCode.DUPLICATE_VALUE
            ? ALREADY_SAVED
            : 'Salesforce did not accept the record. Ask your administrator to check your access.');
      }
    }
  }
}
