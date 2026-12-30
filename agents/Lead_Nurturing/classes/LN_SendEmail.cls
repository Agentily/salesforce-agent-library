/**
 * Backs Lead_Nurturing action send_email: target "apex://LN_SendEmail".
 * Honours the Lead's email opt-out, and logs the email on the Lead itself, so
 * no separate logging step can be forgotten or logged without a send.
 */
public with sharing class LN_SendEmail {
  public class Request {
    @InvocableVariable(
      label='Lead Id'
      description='Lead record Id'
      required=true
    )
    public String leadId;
    @InvocableVariable(
      label='Subject'
      description='Email subject'
      required=true
    )
    public String subject;
    @InvocableVariable(
      label='Body'
      description='Approved plain-text email body'
      required=true
    )
    public String body;
  }
  public class Result {
    @InvocableVariable(
      label='Is Success'
      description='Whether the email was sent'
    )
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Error detail if sending failed'
    )
    public String errorMessage;
  }

  @InvocableMethod(
    label='Send Lead Email'
    description='Send an approved email to the Lead and log it as an activity'
  )
  public static List<Result> execute(List<Request> requests) {
    Set<String> ids = new Set<String>();
    for (Request r : requests) {
      ids.add(r.leadId);
    }
    List<Result> out = new List<Result>();
    Map<Id, Lead> leads;
    try {
      leads = new Map<Id, Lead>(
        [
          SELECT Id, Email, HasOptedOutOfEmail
          FROM Lead
          WHERE Id IN :ids
          WITH USER_MODE
        ]
      );
    } catch (Exception e) {
      // Fail closed: if opt-out cannot be read, do not email anyone.
      for (Request r : requests) {
        Result res = new Result();
        res.isSuccess = false;
        res.errorMessage =
          'Nothing was sent, because the email opt-out setting could not be checked: ' +
          e.getMessage();
        out.add(res);
      }
      return out;
    }
    List<Result> pending = new List<Result>();
    List<Messaging.SingleEmailMessage> mails = new List<Messaging.SingleEmailMessage>();
    for (Request r : requests) {
      Result res = new Result();
      res.isSuccess = false;
      out.add(res);
      Lead ld;
      for (Lead candidate : leads.values()) {
        if (
          r.leadId != null &&
          String.valueOf(candidate.Id).startsWith(r.leadId.left(15))
        ) {
          ld = candidate;
        }
      }
      if (ld == null) {
        res.errorMessage = 'Lead not found: ' + r.leadId;
      } else if (ld.HasOptedOutOfEmail) {
        res.errorMessage = 'This lead has opted out of email. Nothing was sent.';
      } else if (String.isBlank(ld.Email)) {
        res.errorMessage = 'This lead has no email address.';
      } else if (hasPlaceholder(r.subject) || hasPlaceholder(r.body)) {
        res.errorMessage = 'Nothing was sent. Replace the text in square brackets first, for example [Your name].';
      } else {
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setTargetObjectId(ld.Id);
        mail.setSubject(r.subject);
        mail.setPlainTextBody(r.body);
        mail.setSaveAsActivity(true);
        mails.add(mail);
        pending.add(res);
      }
    }
    if (!mails.isEmpty()) {
      try {
        List<Messaging.SendEmailResult> sent = Messaging.sendEmail(
          mails,
          false
        );
        for (Integer i = 0; i < sent.size(); i++) {
          pending[i].isSuccess = sent[i].isSuccess();
          if (!sent[i].isSuccess()) {
            pending[i].errorMessage = sent[i].getErrors()[0].getMessage();
          }
        }
      } catch (Exception e) {
        for (Result res : pending) {
          res.errorMessage = 'Email could not be sent: ' + e.getMessage();
        }
      }
    }
    return out;
  }

  /** Draft placeholders such as [Your name] must never reach a customer. */
  private static Boolean hasPlaceholder(String text) {
    return text != null &&
      Pattern.compile('(?i)\\[[^\\]]*\\bname\\b[^\\]]*\\]')
        .matcher(text)
        .find();
  }
}
