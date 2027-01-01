/**
 * Backs Case_Triage action apply_triage — target: "apex://CT_ApplyTriage".
 * The only write in the agent. Saves the values and the reason together, or
 * nothing at all. Runs with the user's own permissions.
 */
public with sharing class CT_ApplyTriage {
  public class Request {
    @InvocableVariable(
      label='Case Reference'
      description='Case number or record Id'
      required=true
    )
    public String caseRef;
    @InvocableVariable(
      label='Priority'
      description='New priority. Blank keeps the current one.'
    )
    public String priority;
    @InvocableVariable(
      label='Case Type'
      description='New type. Blank keeps the current one.'
    )
    public String caseType;
    @InvocableVariable(
      label='Case Reason'
      description='New reason. Blank keeps the current one.'
    )
    public String caseReason;
    @InvocableVariable(
      label='Queue Name'
      description='Queue to route to. Blank keeps the current owner.'
    )
    public String queueName;
    @InvocableVariable(
      label='Explanation'
      description='Why these values were chosen. Saved as a private case comment.'
      required=true
    )
    public String explanation;
  }
  public class Result {
    @InvocableVariable(
      label='Saved Changes'
      description='What was changed on the case'
    )
    public String savedChanges;
    @InvocableVariable(
      label='Is Success'
      description='Whether everything was saved'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Why nothing was saved, if it failed'
    )
    public String errorMessage;
  }
  private class TriageException extends Exception {
  }

  /**
   * Set priority, type, reason and queue on one case and record why.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='CT Apply Triage'
    description='Set priority, type, reason and queue on one case and record why (write; requires prior user confirmation)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request req : requests) {
      Result res = new Result();
      Savepoint sp = Database.setSavepoint();
      try {
        res.savedChanges = apply(req);
        res.isSuccess = true;
      } catch (Exception e) {
        Database.rollback(sp);
        res.isSuccess = false;
        res.errorMessage = 'Nothing was saved. ' + safeMessage(e);
      }
      out.add(res);
    }
    return out;
  }

  private static String apply(Request req) {
    Case current = CT_CaseContext.find(req.caseRef);
    if (current == null) {
      throw new TriageException(
        'No case found for "' + req.caseRef + '", or you have no access to it.'
      );
    }
    if (current.IsClosed) {
      throw new TriageException('The case is closed.');
    }
    if (String.isBlank(req.explanation)) {
      throw new TriageException('An explanation is required.');
    }
    Case changed = new Case(Id = current.Id);
    List<String> changes = new List<String>();
    setValue(changed, current, Case.Priority, req.priority, changes);
    setValue(changed, current, Case.Type, req.caseType, changes);
    setValue(changed, current, Case.Reason, req.caseReason, changes);
    if (String.isNotBlank(req.queueName)) {
      Group queue = CT_CaseContext.caseQueues()
        .get(req.queueName.trim().toLowerCase());
      if (queue == null) {
        throw new TriageException(
          'No queue named "' + req.queueName + '" accepts cases.'
        );
      }
      if (current.OwnerId != queue.Id) {
        changed.OwnerId = queue.Id;
        changes.add('Owner: ' + current.Owner.Name + ' → ' + queue.Name);
      }
    }
    if (changes.isEmpty()) {
      throw new TriageException('The case already has these values.');
    }
    String summary = String.join(changes, '\n');
    // The comment first: after rerouting, the user may lose access to the case.
    Database.insert(
      new CaseComment(
        ParentId = current.Id,
        IsPublished = false,
        CommentBody = ('Triage with AI assistance, confirmed by the user.\n' +
          summary +
          '\nWhy: ' +
          req.explanation)
          .left(3900)
      ),
      AccessLevel.USER_MODE
    );
    Database.update(changed, AccessLevel.USER_MODE);
    return summary;
  }

  private static void setValue(
    Case changed,
    Case current,
    Schema.SObjectField field,
    String value,
    List<String> changes
  ) {
    if (String.isBlank(value)) {
      return;
    }
    String label = field.getDescribe().getName();
    for (String allowed : CT_CaseContext.values(field)) {
      if (allowed.equalsIgnoreCase(value.trim())) {
        Object before = current.get(field);
        if (before != allowed) {
          changed.put(field, allowed);
          changes.add(
            label +
              ': ' +
              (before == null ? 'not set' : String.valueOf(before)) +
              ' → ' +
              allowed
          );
        }
        return;
      }
    }
    throw new TriageException(
      '"' + value + '" is not a valid ' + label.toLowerCase() + '.'
    );
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    if (e instanceof TriageException) {
      return e.getMessage();
    }
    if (e instanceof DmlException && ((DmlException) e).getNumDml() > 0) {
      return ((DmlException) e).getDmlMessage(0);
    }
    return 'Something went wrong. You may not have access to this data.';
  }
}
