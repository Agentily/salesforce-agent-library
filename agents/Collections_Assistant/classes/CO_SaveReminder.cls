/**
 * Backs Collections_Assistant action save_reminder: target "apex://CO_SaveReminder".
 * Saves a reviewed reminder draft as a Task for the running user. It never
 * sends anything. Writes the draft again and saves it only if it is still
 * exactly what the user agreed to.
 */
public with sharing class CO_SaveReminder {
  private static final String NOT_SAVED = 'The reminder was not saved. ';
  private static final String TASK_HEADER = 'DRAFT, NOT SENT. Check it against the collection rules that apply to this customer, and against the latest payments, before you use it.\n\n';

  /** One confirmed reminder. */
  public class Request {
    @InvocableVariable(
      label='Account Id'
      description='Account Id returned by CO_PrepareReminder'
      required=true
    )
    public String accountId;
    @InvocableVariable(
      label='Tone'
      description='The tone the user confirmed, or blank'
    )
    public String tone;
    @InvocableVariable(
      label='Note'
      description='The added sentence the user confirmed, or blank'
    )
    public String note;
    @InvocableVariable(
      label='Confirmed Proposal'
      description='The exact text the user agreed to, from CO_PrepareReminder'
      required=true
    )
    public String confirmedProposal;
  }

  /** What happened. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What happened, to repeat to the user'
    )
    public String message = '';
    @InvocableVariable(label='Task Id' description='Id of the saved Task')
    public String taskId = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the draft was saved'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the draft was not saved'
    )
    public String errorMessage = '';
  }

  /**
   * Saves confirmed drafts.
   * @param requests The confirmed reminders
   * @return One result for each request
   */
  @InvocableMethod(
    label='CO Save Reminder'
    description='Save a confirmed reminder draft as a Task for the running user. Sends nothing.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<CO_ReminderWriter.Order> orders = new List<CO_ReminderWriter.Order>();
    List<String> references = new List<String>();
    for (Request request : requests) {
      results.add(new Result());
      CO_ReminderWriter.Order item = new CO_ReminderWriter.Order();
      item.accountRef = request.accountId;
      item.tone = request.tone;
      item.note = request.note;
      orders.add(item);
      references.add(request.accountId);
    }
    try {
      Set<Id> accountIds = new Set<Id>();
      for (CO_AccountFinder.Match match : CO_AccountFinder.find(references)) {
        if (match.record != null) {
          accountIds.add(match.record.Id);
        }
      }
      CO_SafetyChecks.lockAccounts(accountIds);
      saveAll(requests, CO_ReminderWriter.write(orders), results);
    } catch (CO_Rules.CollectionsException e) {
      failAll(results, NOT_SAVED + e.getMessage());
    } catch (QueryException e) {
      failAll(results, NOT_SAVED + CO_Rules.UNAVAILABLE);
    }
    return results;
  }

  private static void saveAll(
    List<Request> requests,
    List<CO_ReminderWriter.Reminder> reminders,
    List<Result> results
  ) {
    List<Task> tasks = new List<Task>();
    List<Integer> positions = new List<Integer>();
    Set<Id> usedAccountIds = new Set<Id>();
    for (Integer i = 0; i < reminders.size(); i++) {
      CO_ReminderWriter.Reminder reminder = reminders[i];
      if (reminder.errorMessage != '') {
        results[i].errorMessage = NOT_SAVED + reminder.errorMessage;
      } else if (reminder.proposal != requests[i].confirmedProposal) {
        results[i].errorMessage =
          NOT_SAVED +
          'The invoices or promises have changed since you saw the draft. Please ask for a new one.';
      } else if (!usedAccountIds.add(reminder.accountId)) {
        results[i].errorMessage =
          NOT_SAVED + 'A draft for this account is already being saved.';
      } else {
        tasks.add(toTask(reminder));
        positions.add(i);
      }
    }
    List<Database.SaveResult> saved = Database.insert(
      tasks,
      false,
      AccessLevel.USER_MODE
    );
    for (Integer i = 0; i < saved.size(); i++) {
      Result result = results[positions[i]];
      result.isSuccess = saved[i].isSuccess();
      if (result.isSuccess) {
        result.taskId = saved[i].getId();
        result.message =
          'Saved as a task on ' +
          reminders[positions[i]].accountName +
          ', assigned to you. Nothing was sent. Review it before you use it.';
      } else {
        result.errorMessage = NOT_SAVED + 'Salesforce did not accept the task.';
      }
    }
  }

  private static Task toTask(CO_ReminderWriter.Reminder reminder) {
    return new Task(
      Subject = (CO_SafetyChecks.DRAFT_SUBJECT + reminder.accountName)
        .left(255),
      Description = TASK_HEADER + reminder.letter,
      WhatId = reminder.accountId,
      WhoId = reminder.contactId,
      OwnerId = UserInfo.getUserId(),
      ActivityDate = Date.today(),
      Status = 'Not Started',
      Priority = 'Normal'
    );
  }

  private static void failAll(List<Result> results, String errorMessage) {
    for (Result result : results) {
      result.isSuccess = false;
      result.errorMessage = errorMessage;
    }
  }
}
