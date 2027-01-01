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

  /**
   * Send an approved email to the Lead and log it as an activity.
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Send Lead Email'
    description='Send an approved email to the Lead and log it as an activity'
  )
  public static List<Result> execute(List<Request> requests) {
    Set<Id> ids = new Set<Id>();
    for (Request r : requests) {
      ids.add(LN_LeadIds.parse(r.leadId));
    }
    ids.remove(null);
    List<Result> out = new List<Result>();
    Map<Id, Lead> leads = new Map<Id, Lead>();
    try {
      if (!ids.isEmpty()) {
        leads.putAll(
          [
            SELECT Id, Email, HasOptedOutOfEmail
            FROM Lead
            WHERE Id IN :ids
            WITH USER_MODE
          ]
        );
      }
    } catch (Exception e) {
      // Fail closed: if opt-out cannot be read, do not email anyone.
      for (Request r : requests) {
        Result res = new Result();
        res.isSuccess = false;
        res.errorMessage =
          'Nothing was sent, because the email opt-out setting could not be checked: ' +
          safeMessage(e);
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
      Lead ld = leads.get(LN_LeadIds.parse(r.leadId));
      if (ld == null) {
        res.errorMessage = LN_LeadIds.notFound(r.leadId);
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
          res.errorMessage = 'Email could not be sent: ' + safeMessage(e);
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

  /** A message that is safe to show: no system details. */
  private static String safeMessage(Exception e) {
    if (e instanceof EmailException && ((EmailException) e).getNumDml() > 0) {
      return ((EmailException) e).getDmlMessage(0);
    }
    return 'Something went wrong. You may not have access to this data.';
  }
}
