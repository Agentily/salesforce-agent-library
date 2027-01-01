/**
 * The rules for a first report of a loss. Used before the customer is asked and
 * again when the claim is saved, so both always agree. Saves nothing, and never
 * decides whether a loss is covered.
 */
public with sharing class CI_ClaimChecker {
  public static final String NO_POLICY = 'No policy with that number was found for you.';
  private static final Integer MAX_PLACE = 255;
  private static final Integer MAX_STORY = 3000;
  private static final Integer MAX_REFERENCE = 80;
  private static final Map<String, String> HURT_ANSWERS = new Map<String, String>{
    'yes' => 'Yes',
    'no' => 'No',
    'not known' => 'Not Known'
  };

  /** What the customer reported, as text from the agent. */
  public class Report {
    public String contactId;
    public String policyNumber;
    public String lossType;
    public String lossDate;
    public String lossPlace;
    public String whatHappened;
    public String someoneHurt;
    public String inDanger;
    public String outsideReference;
  }

  /** The checked report. */
  public class Proposal {
    /** The claim to save. Null if the report was refused. */
    public CI_Claim__c claim;
    /** Number of the policy the claim is for. */
    public String policyNumber = '';
    /** The report, exactly as the customer must see it. */
    public String summary = '';
    /** Why the report was refused, or blank. */
    public String errorMessage = '';
  }

  /**
   * Checks reports.
   * @param reports What the customers said
   * @return One proposal for each report, in the same order
   */
  public static List<Proposal> check(List<Report> reports) {
    Map<Id, List<CI_Policy__c>> policiesByContact = CI_Records.getPolicies(
      getContactIds(reports)
    );
    List<Proposal> proposals = new List<Proposal>();
    Set<Id> policyIds = new Set<Id>();
    Set<Date> lossDates = new Set<Date>();
    for (Report report : reports) {
      Proposal proposal = checkOne(report, policiesByContact);
      proposals.add(proposal);
      if (proposal.claim != null) {
        policyIds.add(proposal.claim.Policy__c);
        lossDates.add(proposal.claim.Loss_Date__c);
      }
    }
    refuseDuplicates(proposals, CI_Records.getClaimsOn(policyIds, lossDates));
    return proposals;
  }

  /**
   * Collects the contacts that reports are about.
   * @param reports What the customers said
   * @return Valid contact Ids only
   */
  public static Set<Id> getContactIds(List<Report> reports) {
    Set<Id> contactIds = new Set<Id>();
    for (Report report : reports) {
      contactIds.add(CI_TextRules.toContactId(report.contactId));
    }
    contactIds.remove(null);
    return contactIds;
  }

  /**
   * Names what makes two claims the same: policy, type of loss and day.
   * @param claim A claim
   * @return A key for comparing
   */
  public static String toKey(CI_Claim__c claim) {
    return claim.Policy__c +
      '|' +
      claim.Loss_Type__c?.toLowerCase() +
      '|' +
      String.valueOf(claim.Loss_Date__c);
  }

  private static Proposal checkOne(
    Report report,
    Map<Id, List<CI_Policy__c>> policiesByContact
  ) {
    Proposal proposal = new Proposal();
    Id contactId = CI_TextRules.toContactId(report.contactId);
    Date lossDate = CI_TextRules.parseDay(report.lossDate);
    CI_Policy__c policy = findPolicy(
      policiesByContact.get(contactId),
      report.policyNumber,
      lossDate
    );
    CI_Loss_Type__mdt lossType = CI_LossTypes.find(report.lossType);
    String place = CI_TextRules.redact(report.lossPlace);
    String story = CI_TextRules.redact(report.whatHappened);
    String reference = CI_TextRules.redact(report.outsideReference);
    String hurt = HURT_ANSWERS.get(
      CI_TextRules.clean(report.someoneHurt).toLowerCase()
    );

    if (String.isBlank(report.policyNumber)) {
      proposal.errorMessage = 'The policy is missing. Which policy is this about?';
    } else if (policy == null) {
      proposal.errorMessage = NO_POLICY;
    } else if (lossType == null) {
      proposal.errorMessage =
        'The type of loss must be one of these: ' +
        CI_LossTypes.getNames() +
        '.';
    } else if (lossDate == null) {
      proposal.errorMessage = 'The date of the loss is not clear. Please give the day, month and year.';
    } else if (lossDate > Date.today()) {
      proposal.errorMessage = 'The date of the loss can\'t be in the future. Please check the date.';
    } else if (hurt == null) {
      proposal.errorMessage = 'It is not clear whether anyone was hurt. Please answer yes, no or not known.';
    } else if (place == '') {
      proposal.errorMessage = 'The place is missing. Where did it happen?';
    } else if (story == '') {
      proposal.errorMessage = 'A short description is missing. What happened?';
    } else if (place.length() > MAX_PLACE) {
      proposal.errorMessage = tooLong('place', MAX_PLACE);
    } else if (story.length() > MAX_STORY) {
      proposal.errorMessage = tooLong('description', MAX_STORY);
    } else if (reference.length() > MAX_REFERENCE) {
      proposal.errorMessage = tooLong('reference', MAX_REFERENCE);
    } else {
      proposal.policyNumber = policy.Name;
      proposal.claim = new CI_Claim__c(
        Policy__c = policy.Id,
        Contact__c = contactId,
        Loss_Type__c = lossType.MasterLabel,
        Loss_Date__c = lossDate,
        Loss_Location__c = place,
        What_Happened__c = story,
        Someone_Hurt__c = hurt,
        Outside_Reference__c = reference,
        Urgent__c = hurt == 'Yes' || isYes(report.inDanger),
        Outside_Policy_Dates__c = !isInPeriod(policy, lossDate),
        Status__c = 'Reported'
      );
      proposal.summary = summarise(proposal.claim, policy);
    }
    return proposal;
  }

  // A renewed policy can have one record per period, all with the same number.
  // Take the one for the loss date, or else the latest.
  private static CI_Policy__c findPolicy(
    List<CI_Policy__c> policies,
    String policyNumber,
    Date lossDate
  ) {
    String wanted = CI_TextRules.toKey(policyNumber);
    CI_Policy__c latest;
    for (CI_Policy__c policy : policies ?? new List<CI_Policy__c>()) {
      if (wanted != '' && CI_TextRules.toKey(policy.Name) == wanted) {
        if (lossDate != null && isInPeriod(policy, lossDate)) {
          return policy;
        }
        latest = latest ?? policy;
      }
    }
    return latest;
  }

  private static Boolean isInPeriod(CI_Policy__c policy, Date lossDate) {
    return lossDate >= policy.Start_Date__c &&
      (policy.End_Date__c == null ||
      lossDate <= policy.End_Date__c);
  }

  /**
   * Finds out whether the agent passed a yes.
   * @param value Text from the agent, or null
   * @return True only for yes
   */
  public static Boolean isYes(String value) {
    return CI_TextRules.clean(value).equalsIgnoreCase('yes');
  }

  private static String tooLong(String what, Integer maxLength) {
    return 'The ' +
      what +
      ' is too long. Please keep it under ' +
      maxLength +
      ' characters.';
  }

  private static String summarise(CI_Claim__c claim, CI_Policy__c policy) {
    List<String> lines = new List<String>{
      'Policy: ' +
      policy.Name +
      ', ' +
      policy.Policy_Type__c,
      'Type of loss: ' + claim.Loss_Type__c,
      'Date of loss: ' + CI_TextRules.formatLongDay(claim.Loss_Date__c),
      'Where: ' + claim.Loss_Location__c,
      'What happened: ' + claim.What_Happened__c,
      'Anyone hurt: ' + claim.Someone_Hurt__c,
      'Police or other reference: ' +
      (claim.Outside_Reference__c == ''
        ? 'None given'
        : claim.Outside_Reference__c)
    };
    if (claim.Urgent__c) {
      lines.add('Marked urgent for a person: Yes');
    }
    if (claim.Outside_Policy_Dates__c) {
      lines.add(
        'Note: this date is outside the policy dates on record, so the claim is flagged for a person to check. This is not a decision.'
      );
    }
    return String.join(lines, '\n');
  }

  private static void refuseDuplicates(
    List<Proposal> proposals,
    List<CI_Claim__c> existingClaims
  ) {
    Map<String, CI_Claim__c> claimsByKey = new Map<String, CI_Claim__c>();
    for (CI_Claim__c existing : existingClaims) {
      claimsByKey.put(toKey(existing), existing);
    }
    for (Proposal proposal : proposals) {
      CI_Claim__c existing = proposal.claim == null
        ? null
        : claimsByKey.get(toKey(proposal.claim));
      if (existing != null) {
        // Someone else may have reported it, for example an earlier policyholder.
        proposal.errorMessage =
          'This loss is already reported' +
          (existing.Contact__c == proposal.claim.Contact__c
            ? ' as claim ' + existing.Name
            : '') +
          '. A second claim for the same policy, type of loss and date can\'t be opened here. A person can add details or help if this is a separate loss.';
        proposal.claim = null;
        proposal.summary = '';
      }
    }
  }
}
