/** Backs Lead_Nurturing action save_note — target: "apex://LN_SaveNote" */
public with sharing class LN_SaveNote {
  public class Request {
    @InvocableVariable(
      label='Lead Id'
      description='Lead record Id'
      required=true
    )
    public String leadId;
    @InvocableVariable(
      label='Summary'
      description='Interaction summary to store'
    )
    public String summary;
  }
  public class Result {
    @InvocableVariable(
      label='Note Id'
      description='Id of the created note Task'
    )
    public String noteId;
    @InvocableVariable(
      label='Is Success'
      description='Whether the note was saved'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if saving failed'
    )
    public String errorMessage;
  }
  /**
   * Save a summary note as a Task on the Lead.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Save Note'
    description='Save a summary note as a Task on the Lead'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    List<Task> tasks = new List<Task>();
    List<Result> pending = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      res.isSuccess = false;
      out.add(res);
      Id leadId = LN_LeadIds.parse(r.leadId);
      if (leadId == null) {
        res.errorMessage = LN_LeadIds.notFound(r.leadId);
        continue;
      }
      pending.add(res);
      tasks.add(
        new Task(
          WhoId = leadId,
          Subject = 'Interaction Summary',
          Description = r.summary,
          Status = 'Completed',
          ActivityDate = Date.today()
        )
      );
    }
    List<Database.SaveResult> srs = Database.insert(
      tasks,
      false,
      AccessLevel.USER_MODE
    );
    for (Integer i = 0; i < srs.size(); i++) {
      pending[i].isSuccess = srs[i].isSuccess();
      if (srs[i].isSuccess()) {
        pending[i].noteId = srs[i].getId();
      } else {
        pending[i].errorMessage = srs[i].getErrors()[0].getMessage();
      }
    }
    return out;
  }
}
