/**
 * Backs Collections_Assistant action prepare_reminder: target "apex://CO_PrepareReminder".
 * Writes a reminder draft for the user to review. Saves and sends nothing.
 */
public with sharing class CO_PrepareReminder {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Account'
      description='Account name or record Id'
      required=true
    )
    public String accountRef;
    @InvocableVariable(
      label='Tone'
      description='Blank for the tone that fits how late the account is, or a gentler one: friendly, clear or serious'
    )
    public String tone;
    @InvocableVariable(
      label='Note'
      description='One sentence the user wants to add, in their own words, or blank'
    )
    public String note;
  }

  /** The draft, or why there is none. */
  public class Result {
    @InvocableVariable(
      label='Account Id'
      description='Id of the account that was found'
    )
    public String accountId = '';
    @InvocableVariable(
      label='Checked Tone'
      description='The tone that was used'
    )
    public String checkedTone = '';
    @InvocableVariable(
      label='Checked Note'
      description='The added sentence that was used, or blank'
    )
    public String checkedNote = '';
    @InvocableVariable(
      label='Proposal'
      description='The draft and what was left out, exactly as the user must see it'
    )
    public String proposal = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether a draft was written'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why there is no draft'
    )
    public String errorMessage = '';
  }

  /**
   * Prepares drafts.
   * @param requests The reminders to write
   * @return One draft for each request
   */
  @InvocableMethod(
    label='CO Prepare Reminder'
    description='Write a polite payment reminder draft for one account, without saving or sending it'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<CO_ReminderWriter.Order> orders = new List<CO_ReminderWriter.Order>();
    for (Request request : requests) {
      results.add(new Result());
      CO_ReminderWriter.Order item = new CO_ReminderWriter.Order();
      item.accountRef = request.accountRef;
      item.tone = request.tone;
      item.note = request.note;
      orders.add(item);
    }
    try {
      List<CO_ReminderWriter.Reminder> reminders = CO_ReminderWriter.write(
        orders
      );
      for (Integer i = 0; i < results.size(); i++) {
        results[i].isSuccess = reminders[i].errorMessage == '';
        results[i].errorMessage = reminders[i].errorMessage;
        results[i].proposal = reminders[i].proposal;
        results[i].accountId = reminders[i].accountId ?? '';
        results[i].checkedTone = reminders[i].tone;
        results[i].checkedNote = reminders[i].note;
      }
    } catch (QueryException e) {
      for (Result result : results) {
        result.errorMessage = CO_Rules.UNAVAILABLE;
      }
    }
    return results;
  }
}
