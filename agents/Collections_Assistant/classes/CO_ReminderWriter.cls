/**
 * Writes payment reminders from fixed, approved wording. The tone follows how
 * late the account is. Disputed invoices are left out, and the text says so.
 * Edit the wording here, and keep it free of threats, fees, legal claims,
 * discounts and payment plans. A person must review every reminder.
 */
public with sharing class CO_ReminderWriter {
  private static final Integer LISTED = 25;
  private static final Integer MAX_NOTE_LENGTH = 200;
  /**
   * Words that may not be in the user's added sentence: legal action, fees,
   * credit reporting, cut-off, discounts, payment plans and payment details.
   */
  private static final Pattern FORBIDDEN = Pattern.compile(
    '(?i)\\b(legal\\w*|law|laws|lawyers?|attorneys?|solicitors?|courts?|sue|sued|suing|lawsuits?|litigat\\w*|bailiffs?|police|prosecut\\w*|collectors?|(collections?|recovery) (agenc\\w*|agents?)|third part(y|ies)|fees?|fines?|charges?|charged|interest|penalt\\w*|surcharges?|credit|blacklist\\w*|suspend\\w*|suspension|disconnect\\w*|terminat\\w*|cancel\\w*|cut\\w*|shut\\w*|block\\w*|restrict\\w*|stop\\w*|consequences?|discounts?|waiv\\w*|write[- ]?offs?|written off|refunds?|rebates?|reduc\\w*|instal\\w*|plans?|cards?|bank\\w*|iban|passwords?|pins?|threat\\w*)\\b|https?:|www\\.|@|\\d'
  );

  /** What the user asked for. */
  public class Order {
    public String accountRef;
    public String tone;
    public String note;
  }

  /** A checked reminder, or why there is none. */
  public class Reminder {
    public Id accountId;
    public String accountName;
    /** Set only when every invoice in the reminder has the same contact. */
    public Id contactId;
    public String tone = '';
    public String note = '';
    public String letter;
    /** Everything the user is shown and agrees to. */
    public String proposal = '';
    public String errorMessage = '';
  }

  /**
   * Writes and checks reminder drafts.
   * @param orders The reminders asked for
   * @return One reminder for each order, in the same order. Saves nothing.
   */
  public static List<Reminder> write(List<Order> orders) {
    List<String> references = new List<String>();
    for (Order item : orders) {
      references.add(item.accountRef);
    }
    List<CO_AccountFinder.Match> matches = CO_AccountFinder.find(references);
    Set<Id> accountIds = new Set<Id>();
    for (CO_AccountFinder.Match match : matches) {
      if (match.record != null) {
        accountIds.add(match.record.Id);
      }
    }
    CO_Ledger.Book book = CO_Ledger.load(accountIds);
    Set<Id> withOpenDraftIds = CO_SafetyChecks.getAccountIdsWithOpenDraft(
      accountIds
    );
    List<Reminder> reminders = new List<Reminder>();
    for (Integer i = 0; i < orders.size(); i++) {
      Reminder result = new Reminder();
      try {
        fill(result, orders[i], matches[i], book, withOpenDraftIds);
      } catch (CO_Rules.CollectionsException e) {
        result.errorMessage = e.getMessage();
      }
      reminders.add(result);
    }
    return reminders;
  }

  private static void fill(
    Reminder result,
    Order item,
    CO_AccountFinder.Match match,
    CO_Ledger.Book book,
    Set<Id> withOpenDraftIds
  ) {
    if (match.record == null) {
      throw new CO_Rules.CollectionsException(match.errorMessage);
    }
    result.accountId = match.record.Id;
    result.accountName = match.record.Name;
    if (book.isTruncated) {
      throw new CO_Rules.CollectionsException(
        'This account has too many open invoices for one reminder.'
      );
    }
    CO_Position position = book.positionsByAccountId.get(match.record.Id) ??
      new CO_Position(match.record.Id, match.record.Name);
    if (position.getCollectable().isEmpty()) {
      throw new CO_Rules.CollectionsException(
        position.getDisputed().isEmpty()
          ? result.accountName +
            ' has no overdue invoices that you can see, so there is nothing to remind them about.'
          : result.accountName +
            ' has no overdue invoices outside a dispute. Disputed invoices are never put in a reminder.'
      );
    }
    if (withOpenDraftIds.contains(result.accountId)) {
      throw new CO_Rules.CollectionsException(
        result.accountName +
        ' already has a reminder draft waiting for review. A person must complete or delete that task before there can be a new one.'
      );
    }
    CO_Rules.Stage stage = chooseStage(
      item.tone,
      CO_Rules.getStage(position.getOldestDaysOverdue())
    );
    result.tone = stage.name().toLowerCase();
    result.note = checkNote(item.note);
    result.contactId = getOnlyContactId(position.getCollectable());
    result.letter = writeLetter(position, stage, result.note);
    result.proposal = writeProposal(position, stage, result.letter);
  }

  // The stage's own tone, or a gentler one if the user asked for it.
  private static CO_Rules.Stage chooseStage(
    String tone,
    CO_Rules.Stage dueStage
  ) {
    if (String.isBlank(tone)) {
      return dueStage;
    }
    for (CO_Rules.Stage stage : CO_Rules.Stage.values()) {
      if (stage.name().equalsIgnoreCase(tone.trim())) {
        if (stage.ordinal() > dueStage.ordinal()) {
          throw new CO_Rules.CollectionsException(
            'The tone follows how late the account is. Here it can be ' +
              dueStage.name().toLowerCase() +
              (dueStage == CO_Rules.Stage.FRIENDLY ? '.' : ' or gentler.')
          );
        }
        return stage;
      }
    }
    throw new CO_Rules.CollectionsException(
      'The tone can be friendly, clear or serious.'
    );
  }

  private static String checkNote(String note) {
    String cleaned = (note ?? '').normalizeSpace();
    if (cleaned.length() > MAX_NOTE_LENGTH) {
      throw new CO_Rules.CollectionsException(
        'The added sentence can have up to ' + MAX_NOTE_LENGTH + ' characters.'
      );
    }
    if (FORBIDDEN.matcher(cleaned).find()) {
      throw new CO_Rules.CollectionsException(
        'That sentence can\'t be added. Added text can\'t mention legal action, fees, credit, service limits, discounts, payment plans or payment details, and can\'t contain numbers or links.'
      );
    }
    return cleaned;
  }

  private static Id getOnlyContactId(List<CO_Position.Invoice> items) {
    for (CO_Position.Invoice item : items) {
      if (item.contactId != items[0].contactId) {
        return null;
      }
    }
    return items[0].contactId;
  }

  private static String writeLetter(
    CO_Position position,
    CO_Rules.Stage stage,
    String note
  ) {
    List<CO_Position.Invoice> items = position.getCollectable();
    Boolean hasOneContact = getOnlyContactId(items) != null;
    List<String> lines = new List<String>{
      'Dear ' +
      (hasOneContact
        ? items[0].contactName
        : position.accountName + ' accounts team') +
      ',',
      '',
      getOpening(stage),
      ''
    };
    for (Integer i = 0; i < Math.min(LISTED, items.size()); i++) {
      lines.add(
        '- ' +
          items[i].invoiceNumber +
          ', due ' +
          CO_Rules.formatDay(items[i].dueDate) +
          ': ' +
          CO_Rules.formatMoney(items[i].balance, items[i].currencyCode)
      );
    }
    if (items.size() > LISTED) {
      lines.add('- and ' + (items.size() - LISTED) + ' more overdue invoices');
    }
    lines.add('');
    lines.add(
      'Total overdue: ' +
      CO_Rules.formatTotals(CO_Position.sumByCurrency(items))
    );
    if (!position.getDisputed().isEmpty()) {
      lines.add('');
      lines.add(
        'Not included, because we are still looking into a question about them: ' +
          getInvoiceNumbers(position.getDisputed()) +
          '.'
      );
    }
    if (note != '') {
      lines.add('');
      lines.add(note);
    }
    lines.add('');
    lines.add(getClosing(stage));
    lines.add('');
    lines.add('Kind regards,');
    lines.add(UserInfo.getName());
    return String.join(lines, '\n');
  }

  private static String getOpening(CO_Rules.Stage stage) {
    switch on stage {
      when FRIENDLY {
        return 'This is a friendly reminder that the payment date for the following has passed. It may simply have been missed.';
      }
      when CLEAR {
        return 'Our records show that the following is still unpaid after its payment date. Could you let us know when we can expect payment?';
      }
      when else {
        return 'The following has been unpaid for some time and needs your attention. Please arrange payment, or contact us if something is holding it up.';
      }
    }
  }

  private static String getClosing(CO_Rules.Stage stage) {
    return stage == CO_Rules.Stage.FRIENDLY
      ? 'If you have already paid, thank you, and please ignore this message. If you have a question about an invoice, please let us know.'
      : 'If you have already paid, please tell us the payment date so that we can check. If you have a question about an invoice or do not agree with it, please let us know.';
  }

  private static String getInvoiceNumbers(List<CO_Position.Invoice> items) {
    List<String> numbers = new List<String>();
    for (Integer i = 0; i < Math.min(LISTED, items.size()); i++) {
      numbers.add(items[i].invoiceNumber);
    }
    return String.join(numbers, ', ') +
      (items.size() > LISTED
        ? ' and ' + (items.size() - LISTED) + ' more'
        : '');
  }

  private static String writeProposal(
    CO_Position position,
    CO_Rules.Stage stage,
    String letter
  ) {
    Integer days = position.getOldestDaysOverdue();
    List<String> lines = new List<String>{
      'Reminder draft for ' +
      position.accountName +
      '. Tone: ' +
      stage.name().toLowerCase() +
      ' (oldest invoice ' +
      days +
      (days == 1 ? ' day' : ' days') +
      ' overdue).'
    };
    if (!position.getDisputed().isEmpty()) {
      lines.add(
        'Left out because of a dispute: ' +
          getInvoiceNumbers(position.getDisputed()) +
          ' (' +
          CO_Rules.formatTotals(
            CO_Position.sumByCurrency(position.getDisputed())
          ) +
          ').'
      );
    }
    for (
      CO_Position.Promise item : position.getPromisesIn(
        CO_Position.PromiseState.WAITING
      )
    ) {
      lines.add(
        'Note for you: they promised ' +
          CO_Rules.formatMoney(item.amount, item.currencyCode) +
          ' by ' +
          CO_Rules.formatDay(item.promiseDate) +
          '. You may want to wait.'
      );
    }
    lines.add('--- draft ---');
    lines.add(letter);
    lines.add('--- end of draft ---');
    return String.join(lines, '\n');
  }
}
