/**
 * Backs read_case. Target: "apex://SR_CaseContext"
 * Reads one case, by Id or case number, as the signed-in user.
 * publicContext leaves out internal comments and tasks, so a reply draft can
 * never quote them.
 */
public with sharing class SR_CaseContext {
  private static final Integer MAX_TEXT = 2000;
  private static final Integer MAX_ITEM = 600;

  public class Request {
    @InvocableVariable(
      label='Case Reference'
      description='Case Id or case number'
      required=true
    )
    public String caseRef;
  }
  public class Result {
    // Blank, not null: the agent script checks for blank to spot a failed read.
    @InvocableVariable(label='Case Label' description='Case number and subject')
    public String caseLabel = '';
    @InvocableVariable(
      label='Context'
      description='Case details, comments, emails and open tasks, for the rep only'
    )
    public String context = '';
    @InvocableVariable(
      label='Public Context'
      description='The same case without internal comments or tasks'
    )
    public String publicContext = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the case was read'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the case could not be read'
    )
    public String errorMessage;
  }

  /**
   * Read a case with its recent comments, emails and open tasks.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Read Case Context'
    description='Read a case with its recent comments, emails and open tasks'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> out = new List<Result>();
    for (Request r : requests) {
      Result res = new Result();
      try {
        fill(res, SR_CaseFinder.find(r.caseRef));
        res.isSuccess = true;
      } catch (Exception e) {
        res.errorMessage = safeMessage(e);
      }
      out.add(res);
    }
    return out;
  }

  private static void fill(Result res, Id caseId) {
    Case c = [
      SELECT
        CaseNumber,
        Subject,
        Status,
        Priority,
        Origin,
        Type,
        Reason,
        IsEscalated,
        IsClosed,
        CreatedDate,
        Description,
        Contact.Name,
        Account.Name
      FROM Case
      WHERE Id = :caseId
      WITH USER_MODE
    ];
    res.caseLabel = c.CaseNumber + ' — ' + text(c.Subject, MAX_ITEM);

    List<String> basics = new List<String>{
      'CASE ' + res.caseLabel,
      'Status: ' +
      c.Status +
      ' | Priority: ' +
      shown(c.Priority),
      'Type: ' +
      shown(c.Type) +
      ' | Reason: ' +
      shown(c.Reason),
      'Origin: ' +
      shown(c.Origin) +
      ' | Opened: ' +
      c.CreatedDate.format(),
      'Escalated: ' +
      (c.IsEscalated ? 'Yes' : 'No') +
      ' | Closed: ' +
      (c.IsClosed ? 'Yes' : 'No'),
      'Contact: ' + shown(c.Contact?.Name),
      'Account: ' + shown(c.Account?.Name),
      '',
      'DESCRIPTION:',
      text(c.Description, MAX_TEXT)
    };

    List<String> allComments = new List<String>();
    List<String> publicComments = new List<String>();
    String commentError;
    try {
      for (CaseComment cc : [
        SELECT CommentBody, IsPublished, CreatedDate
        FROM CaseComment
        WHERE ParentId = :caseId
        WITH USER_MODE
        ORDER BY CreatedDate DESC, Id DESC
        LIMIT 10
      ]) {
        String line =
          '- ' +
          cc.CreatedDate.format() +
          ': ' +
          text(cc.CommentBody, MAX_ITEM);
        allComments.add(
          (cc.IsPublished ? '- [public] ' : '- [internal] ') + line.substring(2)
        );
        if (cc.IsPublished) {
          publicComments.add(line);
        }
      }
    } catch (Exception e) {
      commentError = 'Could not be read: ' + safeMessage(e);
    }

    List<String> emails = new List<String>();
    String emailError;
    try {
      for (EmailMessage em : [
        SELECT Incoming, MessageDate, Subject, TextBody
        FROM EmailMessage
        WHERE ParentId = :caseId AND Status != '5'
        WITH USER_MODE
        ORDER BY MessageDate DESC NULLS LAST
        LIMIT 5
      ]) {
        emails.add(
          '- ' +
            (em.Incoming ? 'From customer' : 'To customer') +
            (em.MessageDate == null ? '' : ', ' + em.MessageDate.format()) +
            ': ' +
            text(em.Subject, 200) +
            ' | ' +
            text(em.TextBody, MAX_ITEM)
        );
      }
    } catch (Exception e) {
      emailError = 'Could not be read: ' + safeMessage(e);
    }

    List<String> tasks = new List<String>();
    String taskError;
    try {
      for (Task t : [
        SELECT Subject, Status, ActivityDate
        FROM Task
        WHERE WhatId = :caseId AND IsClosed = FALSE
        WITH USER_MODE
        ORDER BY ActivityDate NULLS LAST
        LIMIT 5
      ]) {
        tasks.add(
          '- ' +
            text(t.Subject, 200) +
            ' [' +
            t.Status +
            ']' +
            (t.ActivityDate == null ? '' : ', due ' + t.ActivityDate.format())
        );
      }
    } catch (Exception e) {
      taskError = 'Could not be read: ' + safeMessage(e);
    }

    String base = String.join(basics, '\n');
    String mail = section('RECENT EMAILS (newest first)', emails, emailError);
    res.context =
      base +
      section('RECENT COMMENTS (newest first)', allComments, commentError) +
      mail +
      section('OPEN TASKS', tasks, taskError);
    res.publicContext =
      base +
      section('PUBLIC COMMENTS (newest first)', publicComments, commentError) +
      mail;
  }

  private static String section(
    String title,
    List<String> lines,
    String problem
  ) {
    String body = String.join(lines, '\n');
    if (problem != null) {
      body = problem;
    } else if (lines.isEmpty()) {
      body = '- none on record';
    }
    return '\n\n' + title + ':\n' + body;
  }

  private static String shown(String value) {
    return String.isBlank(value) ? 'not set' : value;
  }

  private static String text(String value, Integer max) {
    return String.isBlank(value) ? 'not set' : value.trim().abbreviate(max);
  }

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    if (e instanceof SR_CaseFinder.CaseException) {
      return e.getMessage();
    }
    return 'Something went wrong. You may not have access to this data.';
  }
}
