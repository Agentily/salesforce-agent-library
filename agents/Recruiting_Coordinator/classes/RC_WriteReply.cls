/**
 * Backs Recruiting_Coordinator action write_reply: target "apex://RC_WriteReply".
 * Writes a reply to a question from a candidate, only from approved answers and the facts
 * of a job opening. Saves and sends nothing.
 */
public with sharing class RC_WriteReply {
  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Answer Keys'
      description='Keys of approved answers, separated by commas, or blank'
    )
    public String answerKeys;
    @InvocableVariable(
      label='Opening'
      description='Title or record Id of the job opening, if facts are needed'
    )
    public String opening;
    @InvocableVariable(
      label='Facts'
      description='Opening facts to give, separated by commas: status, location, work arrangement, employment type, closing date'
    )
    public String facts;
  }

  /** The answer to one request. */
  public class Result {
    @InvocableVariable(label='Reply' description='The reply, word for word')
    public String reply = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether a reply was written'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why there is no reply'
    )
    public String errorMessage = '';
  }

  /**
   * Writes replies.
   * @param requests The answers and facts to use
   * @return One result for each request
   */
  @InvocableMethod(
    label='RC Write Reply'
    description='Write a reply to a candidate from approved answers and opening facts. Saves and sends nothing.'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<RC_ReplyWriter.Order> orders = new List<RC_ReplyWriter.Order>();
    for (Request request : requests) {
      RC_ReplyWriter.Order item = new RC_ReplyWriter.Order();
      item.answerKeys = request.answerKeys;
      item.opening = request.opening;
      item.facts = request.facts;
      orders.add(item);
      results.add(new Result());
    }
    try {
      List<RC_ReplyWriter.Reply> replies = RC_ReplyWriter.write(orders);
      for (Integer i = 0; i < replies.size(); i++) {
        results[i].reply = replies[i].text;
        results[i].errorMessage = replies[i].errorMessage;
        results[i].isSuccess = replies[i].errorMessage == '';
      }
    } catch (QueryException noAccess) {
      for (Result result : results) {
        result.errorMessage = RC_Rules.UNAVAILABLE;
      }
    }
    return results;
  }
}
