/**
 * Backs the log_turn action, which the script runs once for each message in a
 * practice call. Keeps the seller's exact words in a log with a fixed maximum
 * size, recognises stop words, and says which objection is due. Reads and saves
 * no records.
 */
public with sharing class SC_LogTurn {
  public static final Integer MAX_TURNS = 25;
  public static final Integer MAX_LINE = 800;
  public static final String SELLER_PREFIX = 'Seller ';
  private static final String NONE = 'none';
  // The first objection comes with the seller's second message, then every second one.
  private static final Integer TURNS_PER_OBJECTION = 2;

  // Parts of a message, split at punctuation: a stop word counts in any of them.
  private static final Pattern PARTS = Pattern.compile('[^.!?,;:\\n]+');
  private static final Pattern STOP_PHRASE = Pattern.compile(
    '.*\\b(stop|end|finish|quit|exit|leave|cancel|abort)( the| this| my| our)? ?' +
    '(practice|practise|practicing|practising|role ?play|simulation|exercise|call practice|practice call)\\b(?! of\\b).*'
  );
  private static final Pattern STOP_ALONE = Pattern.compile(
    '(ok |okay |please |can we |could we |can you |i want to |i would like to |i d like to |i need to |let s |lets |let us )*' +
      '(stop|quit|exit|end|abort|end it|end this|finish|i m done|i am done)' +
      '( now| here| please| it| this| there| thanks| thank you| right now)*'
  );

  /** Input of the action. */
  public class Request {
    @InvocableVariable(label='Transcript' description='The log so far')
    public String transcript;
    @InvocableVariable(
      label='Turn Count'
      description='Seller messages logged so far, as a whole number'
    )
    public String turnCount;
    @InvocableVariable(
      label='Message Text'
      description='The seller\'s latest message, word for word'
      required=true
    )
    public String messageText;
    @InvocableVariable(
      label='Objections'
      description='Objections of the scenario, one per line'
    )
    public String objections;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(label='Transcript' description='The updated log')
    public String transcript = '';
    @InvocableVariable(
      label='Turn Count'
      description='Seller messages logged, as a whole number'
    )
    public String turnCount = '0';
    @InvocableVariable(
      label='Objection Due'
      description='Objection the buyer raises now, or none'
    )
    public String objectionDue = NONE;
    @InvocableVariable(
      label='Call Over'
      description='Whether the seller stopped the call or reached the maximum'
    )
    public Boolean isCallOver = false;
    @InvocableVariable(
      label='Is Success'
      description='Whether the message was handled'
    )
    public Boolean isSuccess = true;
  }

  /**
   * Adds messages to their logs.
   * @param requests the logs and the new messages
   * @return one result per request, in the same order
   */
  @InvocableMethod(
    label='SC Log Turn'
    description='Add the seller\'s message to the practice log and check for stop words'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      results.add(log(request));
    }
    return results;
  }

  private static Result log(Request request) {
    Result result = new Result();
    result.transcript = request.transcript ?? '';
    Integer turns = toNumber(request.turnCount);
    String message = request.messageText ?? '';
    Integer stopPosition = findStop(message);
    result.isCallOver = stopPosition >= 0;
    // Words before the stop word still belong to the call.
    String spoken = (result.isCallOver ? message.left(stopPosition) : message)
      .normalizeSpace();
    if (hasWords(spoken) && turns < MAX_TURNS) {
      turns++;
      result.transcript = addLine(
        result.transcript,
        SELLER_PREFIX + turns + ': ' + spoken.left(MAX_LINE)
      );
    }
    result.turnCount = String.valueOf(turns);
    result.isCallOver = result.isCallOver || turns >= MAX_TURNS;
    if (!result.isCallOver) {
      addObjection(result, turns, SC_Playbook.splitLines(request.objections));
    }
    return result;
  }

  private static void addObjection(
    Result result,
    Integer turns,
    List<String> objections
  ) {
    Integer position = turns / TURNS_PER_OBJECTION - 1;
    if (
      Math.mod(turns, TURNS_PER_OBJECTION) == 0 &&
      position >= 0 &&
      position < objections.size()
    ) {
      result.objectionDue = objections[position];
      result.transcript = addLine(
        result.transcript,
        'Buyer objection after message ' +
          turns +
          ': ' +
          objections[position].left(MAX_LINE)
      );
    }
  }

  /** Returns where the part with a stop word starts, or -1. */
  private static Integer findStop(String message) {
    Matcher part = PARTS.matcher(message.toLowerCase());
    while (part.find()) {
      String words = part.group().replaceAll('[^\\p{L}\\p{N}]+', ' ').trim();
      if (
        STOP_ALONE.matcher(words).matches() ||
        STOP_PHRASE.matcher(words).matches()
      ) {
        return part.start();
      }
    }
    return -1;
  }

  private static Boolean hasWords(String text) {
    return Pattern.compile('[\\p{L}\\p{N}]').matcher(text).find();
  }

  private static String addLine(String log, String line) {
    return log == '' ? line : log + '\n' + line;
  }

  private static Integer toNumber(String value) {
    return String.isNotBlank(value) && Pattern.matches('\\d{1,3}', value.trim())
      ? Integer.valueOf(value.trim())
      : 0;
  }
}
