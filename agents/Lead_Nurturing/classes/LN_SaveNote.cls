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
  @InvocableMethod(
    label='Save Note'
    description='Save a summary note as a Task on the Lead'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    List<Task> tasks = new List<Task>();
    for (Request r : requests) {
      tasks.add(
        new Task(
          WhoId = r.leadId,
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
    for (Database.SaveResult sr : srs) {
      Result res = new Result();
      if (sr.isSuccess()) {
        res.isSuccess = true;
        res.noteId = sr.getId();
      } else {
        res.isSuccess = false;
        res.errorMessage = sr.getErrors()[0].getMessage();
      }
      out.add(res);
    }
    return out;
  }
}
