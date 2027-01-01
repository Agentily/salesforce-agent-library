/**
 * Backs Website_Lead_Concierge action save_lead: target "apex://WL_SaveLead".
 * Checks everything again and creates a new lead. The reply is the same whether
 * or not the email address was already known.
 */
public with sharing class WL_SaveLead {
  @TestVisible
  private static final String THANKS = 'Thank you. Your details have been passed to our team.';
  @TestVisible
  private static final String ALREADY_SAVED = 'Your details were already passed to our team in this conversation. They were not changed.';
  private static final String CLOSED = 'Contact details cannot be taken right now. Nothing was saved.';
  private static final String FAILED = 'Your details could not be saved. Please try again later.';
  private static final String LEAD_CREATED = 'Lead created';
  private static final String NEEDS_REVIEW = 'Needs review';

  /** Input of the action. */
  public class Request {
    @InvocableVariable(label='Name' description='Checked name')
    public String fullName;
    @InvocableVariable(label='Company' description='Checked company')
    public String company;
    @InvocableVariable(label='Email' description='Checked email address')
    public String email;
    @InvocableVariable(label='Need' description='Checked need')
    public String need;
    @InvocableVariable(label='Company Size' description='Checked company size')
    public String companySize;
    @InvocableVariable(label='Timing' description='Checked timing')
    public String timing;
    @InvocableVariable(
      label='Consent Shown'
      description='Consent wording the visitor agreed to'
    )
    public String consentShown;
    @InvocableVariable(
      label='Session Id'
      description='Messaging Session Id from the platform, never from the visitor'
    )
    public String sessionId;
  }

  /** Output of the action. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What happened, to tell the visitor. Blank if nothing was saved.'
    )
    public String message = '';
    @InvocableVariable(
      label='Booking Key'
      description='Random key that ties a meeting to this enquiry. Never show it.'
    )
    public String bookingKey = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the details were saved'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why nothing was saved. Safe to show the visitor.'
    )
    public String errorMessage = '';
  }

  /** One accepted request on its way to being saved. */
  private class Candidate {
    private WL_Rules.Details details;
    private String sessionKey;
    private Boolean isDuplicate;
    private Result result;
  }

  /**
   * Saves confirmed details as leads.
   * @param requests Details the visitors confirmed, with the consent wording they saw
   * @return Whether each was saved, and its booking key
   */
  @InvocableMethod(
    label='Save Website Lead'
    description='Create a lead from the details the visitor confirmed'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<Candidate> candidates = new List<Candidate>();
    for (Request request : requests) {
      Result result = new Result();
      results.add(result);
      try {
        candidates.add(toCandidate(request, result));
      } catch (WL_Rules.VisitorException refusal) {
        result.errorMessage = refusal.getMessage();
      } catch (WL_Rules.SetupException setupProblem) {
        WL_Rules.logProblem('WL_SaveLead', setupProblem);
        result.errorMessage = CLOSED;
      }
    }
    if (candidates.isEmpty()) {
      return results;
    }
    Savepoint beforeSave = Database.setSavepoint();
    try {
      // Locked, so the limits hold when two visitors save at the same moment.
      WL_SystemAccess.lock('leads');
      saveLeads(refuseRepeats(candidates));
    } catch (Exception problem) {
      Database.rollback(beforeSave);
      WL_Rules.logProblem('WL_SaveLead', problem);
      for (Candidate unsaved : candidates) {
        unsaved.result.isSuccess = false;
        unsaved.result.message = '';
        unsaved.result.bookingKey = '';
        unsaved.result.errorMessage = FAILED;
      }
    }
    return results;
  }

  private static Candidate toCandidate(Request request, Result result) {
    WL_Rules.Details raw = new WL_Rules.Details();
    raw.fullName = request.fullName;
    raw.company = request.company;
    raw.email = request.email;
    raw.need = request.need;
    raw.companySize = request.companySize;
    raw.timing = request.timing;
    if (!WL_Rules.isCurrentConsent(request.consentShown)) {
      throw new WL_Rules.VisitorException(
        'The consent wording needs to be shown and agreed to first.'
      );
    }
    Candidate accepted = new Candidate();
    accepted.details = WL_Rules.check(raw);
    accepted.sessionKey = toSessionKey(request.sessionId);
    accepted.result = result;
    return accepted;
  }

  /** Null when there is no messaging session, for example in a preview. */
  private static String toSessionKey(String value) {
    if (value instanceof Id) {
      Id recordId = (Id) value;
      if (String.valueOf(recordId.getSobjectType()) == 'MessagingSession') {
        return recordId;
      }
    }
    return null;
  }

  /** Applies one lead per messaging session, and the daily limit. */
  private static List<Candidate> refuseRepeats(List<Candidate> candidates) {
    Set<String> sessionKeys = new Set<String>();
    for (Candidate current : candidates) {
      sessionKeys.add(current.sessionKey);
    }
    Map<String, WL_Enquiry__c> earlierBySession = WL_SystemAccess.getEnquiriesBySession(
      sessionKeys
    );
    Integer leadsLeft = WL_Rules.getLeadsLeft();
    Set<String> usedSessions = new Set<String>();
    List<Candidate> toSave = new List<Candidate>();
    for (Candidate current : candidates) {
      WL_Enquiry__c earlier = earlierBySession.get(current.sessionKey);
      if (earlier != null) {
        current.result.bookingKey = earlier.Booking_Key__c;
        current.result.message = ALREADY_SAVED;
        current.result.isSuccess = true;
      } else if (leadsLeft <= 0 || usedSessions.contains(current.sessionKey)) {
        current.result.errorMessage = CLOSED;
      } else {
        leadsLeft--;
        toSave.add(current);
        if (current.sessionKey != null) {
          usedSessions.add(current.sessionKey);
        }
      }
    }
    return toSave;
  }

  private static void saveLeads(List<Candidate> candidates) {
    if (candidates.isEmpty()) {
      return;
    }
    Set<String> emails = new Set<String>();
    for (Candidate current : candidates) {
      emails.add(current.details.email);
    }
    Set<String> knownEmails = WL_SystemAccess.getKnownEmails(emails);
    Id ownerId = getLeadOwnerId();
    List<Lead> leads = new List<Lead>();
    for (Candidate current : candidates) {
      current.isDuplicate = knownEmails.contains(current.details.email);
      leads.add(buildLead(current, ownerId));
    }
    List<Database.SaveResult> saveResults = WL_SystemAccess.insertLeads(
      leads,
      ownerId == null
    );
    List<WL_Enquiry__c> enquiries = new List<WL_Enquiry__c>();
    for (Integer i = 0; i < candidates.size(); i++) {
      WL_Enquiry__c enquiry = buildEnquiry(candidates[i], saveResults[i]);
      enquiries.add(enquiry);
      candidates[i].result.bookingKey = enquiry.Booking_Key__c;
      candidates[i].result.message = THANKS;
      candidates[i].result.isSuccess = true;
    }
    WL_SystemAccess.saveEnquiries(enquiries);
  }

  private static Lead buildLead(Candidate current, Id ownerId) {
    WL_Rules.Details details = current.details;
    Integer lastSpace = details.fullName.lastIndexOf(' ');
    Lead newLead = new Lead(
      FirstName = lastSpace < 0
        ? null
        : details.fullName.left(lastSpace).left(40),
      LastName = details.fullName.substring(lastSpace + 1),
      Company = details.company,
      Email = details.email,
      LeadSource = WL_Rules.setting.Lead_Source__c,
      Description = 'From the website chat. The visitor typed these details and the email address was not verified.\n' +
        details.summarize() +
        (current.isDuplicate
          ? '\nPossible duplicate: a lead or contact with this email address already existed.'
          : '')
    );
    if (ownerId != null) {
      newLead.OwnerId = ownerId;
    }
    return newLead;
  }

  private static WL_Enquiry__c buildEnquiry(
    Candidate current,
    Database.SaveResult saveResult
  ) {
    WL_Enquiry__c enquiry = new WL_Enquiry__c(
      Booking_Key__c = EncodingUtil.convertToHex(Crypto.generateAesKey(256)),
      Session_Key__c = current.sessionKey,
      Status__c = saveResult.isSuccess() ? LEAD_CREATED : NEEDS_REVIEW,
      Lead__c = saveResult.isSuccess() ? saveResult.getId() : null,
      Possible_Duplicate__c = current.isDuplicate,
      Consent_Wording__c = WL_Rules.getConsentText(),
      Consent_Given_At__c = Datetime.now()
    );
    if (!saveResult.isSuccess()) {
      // A duplicate or validation rule blocked the lead: keep the details for staff.
      enquiry.Details__c = current.details.summarize();
      enquiry.Review_Reason__c = saveResult.getErrors()[0]
        .getMessage()
        .left(255);
    }
    return enquiry;
  }

  /** The configured user or queue. Null means the active assignment rule decides. */
  private static Id getLeadOwnerId() {
    String ownerName = WL_Rules.tidy(WL_Rules.setting.Lead_Owner__c);
    if (ownerName == '') {
      return null;
    }
    Id ownerId = WL_SystemAccess.getActiveUser(ownerName)?.Id ??
      WL_SystemAccess.getQueueId(ownerName);
    if (ownerId == null) {
      System.debug(LoggingLevel.ERROR, 'WL_SaveLead: Lead Owner not found.');
    }
    return ownerId;
  }
}
