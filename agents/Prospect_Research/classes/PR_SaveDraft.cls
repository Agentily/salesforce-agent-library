/**
 * Backs save_draft. Target: "apex://PR_SaveDraft"
 * Saves a confirmed draft as an open Task on the contact or lead. It never
 * sends email. Every rule is checked again here, whoever calls it.
 */
public with sharing class PR_SaveDraft {
  private static final String SUBJECT_PREFIX = 'Outreach draft: ';
  private static final String SUBJECT_FILTER = SUBJECT_PREFIX + '%';
  private static final Integer MAX_EXISTING = 1000;
  private static final Integer MAX_TASK_SUBJECT = 255;
  private static final String NO_VALUE = 'none';
  private static final String SAVE_REFUSED = 'Nothing was saved. Salesforce did not accept the task. Check that you can create tasks for this person, or ask your admin.';

  /** A draft the seller confirmed. */
  public class Request {
    @InvocableVariable(
      label='Record Id'
      description='Contact or lead the draft is for'
      required=true
    )
    public String recordId;
    @InvocableVariable(
      label='Email Subject'
      description='Subject the seller confirmed'
      required=true
    )
    public String emailSubject;
    @InvocableVariable(
      label='Email Body'
      description='Text the seller confirmed'
      required=true
    )
    public String emailBody;
  }

  /** What was saved, or why nothing was. */
  public class Result {
    @InvocableVariable(label='Task Id' description='Id of the saved Task')
    public String taskId = NO_VALUE;
    @InvocableVariable(
      label='Confirmation'
      description='What was saved, to repeat to the seller'
    )
    public String confirmation = NO_VALUE;
    @InvocableVariable(
      label='Is Success'
      description='Whether a new Task was saved'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why nothing was saved'
    )
    public String errorMessage = NO_VALUE;
  }

  /**
   * Saves each draft that passes the rules.
   * @param requests Drafts to save
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Save Outreach Draft'
    description='Save a confirmed outreach draft as an open Task on the contact or lead. Sends nothing.'
  )
  public static List<Result> execute(List<Request> requests) {
    Set<Id> personIds = new Set<Id>();
    for (Request request : requests) {
      personIds.add(PR_TextUtil.toRecordId(request.recordId));
    }
    Map<Id, PR_PersonSelector.Person> peopleById;
    Set<String> savedKeys;
    try {
      peopleById = PR_PersonSelector.getPeopleById(personIds);
      savedKeys = getSavedKeys(peopleById.keySet());
    } catch (QueryException noAccess) {
      // Everyone is then reported as not found, and nothing is saved.
      peopleById = new Map<Id, PR_PersonSelector.Person>();
      savedKeys = new Set<String>();
    }
    PR_OutreachRules.InternalRecords internalRecords = PR_OutreachRules.getInternalRecords(
      peopleById.values()
    );
    List<Result> results = new List<Result>();
    List<Result> pendingResults = new List<Result>();
    List<Task> tasks = new List<Task>();
    for (Request request : requests) {
      Result result = new Result();
      results.add(result);
      PR_PersonSelector.Person person = peopleById.get(
        PR_TextUtil.toRecordId(request.recordId)
      );
      try {
        Task newTask = buildTask(person, request, internalRecords);
        if (!savedKeys.add(getKey(newTask))) {
          throw new PR_OutreachRules.OutreachException(
            'The same draft is already saved as an open task for ' +
              person.name +
              '.'
          );
        }
        tasks.add(newTask);
        pendingResults.add(result);
        result.confirmation =
          'Saved as an open task for ' +
          person.name +
          ', assigned to you. No email was sent.';
      } catch (PR_OutreachRules.OutreachException refusal) {
        result.errorMessage = 'Nothing was saved. ' + refusal.getMessage();
      }
    }
    insertTasks(tasks, pendingResults);
    return results;
  }

  private static Task buildTask(
    PR_PersonSelector.Person person,
    Request request,
    PR_OutreachRules.InternalRecords internalRecords
  ) {
    PR_OutreachRules.Draft draft = new PR_OutreachRules.Draft();
    draft.subject = request.emailSubject?.trim();
    draft.body = request.emailBody?.trim();
    PR_OutreachRules.validate(person, draft, internalRecords);
    String preferences = person.describePreferences();
    return new Task(
      WhoId = person.recordId,
      WhatId = person.accountId,
      Subject = (SUBJECT_PREFIX + draft.subject).left(MAX_TASK_SUBJECT),
      Description = 'DRAFT, NOT SENT\n' +
        (preferences == '' ? '' : preferences + '\n') +
        'Written by an AI assistant from Salesforce data. Review it before you use it.\n\n' +
        'Email subject: ' +
        draft.subject +
        '\n\n' +
        draft.body,
      Status = 'Not Started',
      Priority = 'Normal'
    );
  }

  private static void insertTasks(
    List<Task> tasks,
    List<Result> pendingResults
  ) {
    List<Database.SaveResult> saveResults;
    try {
      saveResults = Database.insert(tasks, false, AccessLevel.USER_MODE);
    } catch (Exception refused) {
      // The user may not create tasks at all, or automation in the org failed.
      saveResults = new List<Database.SaveResult>();
    }
    for (Integer i = 0; i < pendingResults.size(); i++) {
      Result result = pendingResults[i];
      result.isSuccess = i < saveResults.size() && saveResults[i].isSuccess();
      if (result.isSuccess) {
        result.taskId = saveResults[i].getId();
      } else {
        result.confirmation = NO_VALUE;
        result.errorMessage = SAVE_REFUSED;
      }
    }
  }

  /** Open drafts this user already saved for these people. */
  private static Set<String> getSavedKeys(Set<Id> personIds) {
    Set<String> savedKeys = new Set<String>();
    for (Task savedTask : [
      SELECT WhoId, Subject, Description
      FROM Task
      WHERE
        WhoId IN :personIds
        AND OwnerId = :UserInfo.getUserId()
        AND IsClosed = FALSE
        AND Subject LIKE :SUBJECT_FILTER
      WITH USER_MODE
      ORDER BY CreatedDate DESC
      LIMIT :MAX_EXISTING
    ]) {
      savedKeys.add(getKey(savedTask));
    }
    return savedKeys;
  }

  /** Same person and text, whatever the spacing. */
  private static String getKey(Task outreachTask) {
    return outreachTask.WhoId +
      '|' +
      (outreachTask.Subject +
        '|' +
        outreachTask.Description)
        .replaceAll('\\s+', ' ')
        .trim();
  }
}
