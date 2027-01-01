/**
 * Backs Recruiting_Coordinator action save_draft: target "apex://RC_SaveDraft".
 * Saves the confirmed draft as a Task for the running user. Writes the draft again and
 * saves it only if it is still exactly what the user agreed to. Sends nothing.
 */
public with sharing class RC_SaveDraft {
  private static final String NOT_SAVED = 'The draft was not saved. ';
  private static final String NO_TASK = 'Salesforce did not accept the task. Ask your administrator to check your access to tasks.';
  private static final String TASK_HEADER = 'DRAFT, NOT SENT. Check it against the application before you use it.\n\n';

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Application'
      description='Candidate name, application number or record Id'
      required=true
    )
    public String application;
    @InvocableVariable(
      label='Kind'
      description='received, interview, delay or decision'
      required=true
    )
    public String kind;
    @InvocableVariable(
      label='Confirmed Proposal'
      description='The exact text the user agreed to, from RC_PrepareDraft'
      required=true
    )
    public String confirmedProposal;
  }

  /** The answer to one request. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What happened, to repeat to the user'
    )
    public String message = '';
    @InvocableVariable(label='Task Id' description='The saved Task')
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
   * @param requests The drafts the user confirmed
   * @return One result for each request
   */
  @InvocableMethod(
    label='RC Save Candidate Update'
    description='Save the confirmed draft as a Task for the running user. Sends nothing.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<RC_DraftWriter.Order> orders = new List<RC_DraftWriter.Order>();
    for (Request request : requests) {
      orders.add(new RC_DraftWriter.Order(request.application, request.kind));
      results.add(new Result());
    }
    try {
      Set<Id> applicationIds = new Set<Id>();
      for (RC_DraftWriter.Draft draft : RC_DraftWriter.write(orders)) {
        if (draft.application != null) {
          applicationIds.add(draft.application.Id);
        }
      }
      // Locked first, so that the second check sees every draft already saved.
      RC_SystemAccess.lock(applicationIds);
      saveAll(requests, RC_DraftWriter.write(orders), results);
    } catch (QueryException noAccess) {
      for (Result result : results) {
        result.errorMessage = NOT_SAVED + RC_Rules.UNAVAILABLE;
      }
    } catch (Exception failure) {
      // Missing access to tasks is a TypeException. Nothing was saved then.
      for (Result result : results) {
        result.errorMessage = NOT_SAVED + NO_TASK;
      }
    }
    return results;
  }

  private static void saveAll(
    List<Request> requests,
    List<RC_DraftWriter.Draft> drafts,
    List<Result> results
  ) {
    List<Task> tasks = new List<Task>();
    List<Integer> positions = new List<Integer>();
    Set<String> usedSubjects = new Set<String>();
    for (Integer i = 0; i < drafts.size(); i++) {
      if (drafts[i].errorMessage != '') {
        results[i].errorMessage = NOT_SAVED + drafts[i].errorMessage;
      } else if (drafts[i].proposal != requests[i].confirmedProposal) {
        results[i].errorMessage =
          NOT_SAVED +
          'The application has changed since you saw the draft. Please ask for a new one.';
      } else if (!usedSubjects.add(drafts[i].subject)) {
        results[i].errorMessage =
          NOT_SAVED + 'The same draft is already being saved.';
      } else {
        tasks.add(
          new Task(
            Subject = drafts[i].subject,
            Description = TASK_HEADER + drafts[i].letter,
            WhatId = drafts[i].application.Id,
            OwnerId = UserInfo.getUserId(),
            ActivityDate = RC_Rules.getToday(),
            Status = 'Not Started',
            Priority = 'Normal'
          )
        );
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
          drafts[positions[i]].application.Name +
          ', assigned to you. Nothing was sent. Review it before you use it.';
      } else {
        result.errorMessage = NOT_SAVED + NO_TASK;
      }
    }
  }
}
