/**
 * Works out reasons to reach out from record facts only. Each reason names the
 * record and date behind it. Change the constants to match how your team sells.
 */
public with sharing class PR_OutreachReasons {
  public static final Integer CLOSING_SOON_DAYS = 30;
  public static final Integer RECENT_WIN_DAYS = 90;
  public static final Integer LOST_FROM_DAYS = 90;
  public static final Integer LOST_UNTIL_DAYS = 730;
  public static final Integer NEW_PERSON_DAYS = 30;
  public static final Integer QUIET_DAYS = 60;

  /** One reason to reach out. */
  public class Reason {
    /** The reason and the record fact behind it, for the seller only. */
    public String forSeller;
    /** The same fact without deal names, stages or amounts, for the email. */
    public String forEmail;

    private Reason(String forSeller, String forEmail) {
      this.forSeller = forSeller;
      this.forEmail = forEmail;
    }
  }

  /**
   * Works out the reasons for one record.
   * @param deals Opportunities of the company
   * @param activities Activity with the company or person
   * @param isActivityReadable Whether the user may read activity
   * @param person The contact or lead. Null when the brief is on an account
   * @param leadRecord The lead's own fields. Null for anything but a lead
   * @return Reasons in a fixed order, so a number means the same each time
   */
  public static List<Reason> getReasons(
    List<Opportunity> deals,
    List<PR_BriefSelector.ActivityItem> activities,
    Boolean isActivityReadable,
    PR_PersonSelector.Person person,
    Lead leadRecord
  ) {
    List<Reason> reasons = new List<Reason>();
    addDealReasons(reasons, deals);
    if (isActivityReadable) {
      addQuietReason(reasons, activities);
    }
    // Last, so the numbers match between an account and its contacts.
    addNewPersonReason(reasons, person, leadRecord);
    return reasons;
  }

  /** At most one reason of each type, from the most recent deal. */
  private static void addDealReasons(
    List<Reason> reasons,
    List<Opportunity> deals
  ) {
    Date today = Date.today();
    Map<String, Reason> reasonsByType = new Map<String, Reason>();
    for (Opportunity deal : deals) {
      Integer daysSinceClose = deal.CloseDate.daysBetween(today);
      String dealName = 'opportunity "' + PR_TextUtil.toLine(deal.Name) + '"';
      String day = PR_TextUtil.toDay(deal.CloseDate);
      String month = PR_TextUtil.toMonth(deal.CloseDate);
      String type;
      Reason reason;
      if (!deal.IsClosed && daysSinceClose > 0) {
        type = 'overdue';
        reason = new Reason(
          'Check in on an overdue deal. Fact: ' +
            dealName +
            ' is still open in stage ' +
            deal.StageName +
            ', but its close date was ' +
            day +
            '.',
          'Our companies already have an open sales conversation.'
        );
      } else if (!deal.IsClosed && daysSinceClose >= -CLOSING_SOON_DAYS) {
        type = 'closing';
        reason = new Reason(
          'Help an open deal along. Fact: ' +
            dealName +
            ' is in stage ' +
            deal.StageName +
            ' and is due to close on ' +
            day +
            '.',
          'Our companies already have an open sales conversation.'
        );
      } else if (
        deal.IsWon &&
        daysSinceClose >= 0 &&
        daysSinceClose <= RECENT_WIN_DAYS
      ) {
        type = 'won';
        reason = new Reason(
          'Ask how things are going after a recent win. Fact: ' +
            dealName +
            ' was won on ' +
            day +
            '.',
          'The recipient\'s company chose to work with us in ' + month + '.'
        );
      } else if (
        deal.IsClosed &&
        !deal.IsWon &&
        daysSinceClose >= LOST_FROM_DAYS &&
        daysSinceClose <= LOST_UNTIL_DAYS
      ) {
        type = 'lost';
        reason = new Reason(
          'Ask whether the need is still there. Fact: ' +
            dealName +
            ' was lost on ' +
            day +
            '.',
          'Our companies spoke earlier about working together. That conversation ended in ' +
            month +
            '.'
        );
      }
      if (type != null && !reasonsByType.containsKey(type)) {
        reasonsByType.put(type, reason);
      }
    }
    for (
      String type : new List<String>{ 'overdue', 'closing', 'won', 'lost' }
    ) {
      if (reasonsByType.containsKey(type)) {
        reasons.add(reasonsByType.get(type));
      }
    }
  }

  private static void addNewPersonReason(
    List<Reason> reasons,
    PR_PersonSelector.Person person,
    Lead leadRecord
  ) {
    if (
      person == null ||
      person.createdOn.daysBetween(Date.today()) > NEW_PERSON_DAYS
    ) {
      return;
    }
    String source = leadRecord?.LeadSource == null
      ? ''
      : ' with source ' + PR_TextUtil.toLine(leadRecord.LeadSource);
    reasons.add(
      new Reason(
        'Introduce yourself to a new ' +
          person.kind +
          '. Fact: ' +
          person.name +
          ' was added to Salesforce on ' +
          PR_TextUtil.toDay(person.createdOn) +
          source +
          '.',
        'This is a first introduction to this person.'
      )
    );
  }

  private static void addQuietReason(
    List<Reason> reasons,
    List<PR_BriefSelector.ActivityItem> activities
  ) {
    Date lastDay;
    for (PR_BriefSelector.ActivityItem item : activities) {
      if (item.isDone && (lastDay == null || item.day > lastDay)) {
        lastDay = item.day;
      }
    }
    if (lastDay == null) {
      reasons.add(
        new Reason(
          'Make a first contact. Fact: no completed activity is logged in Salesforce.',
          'No earlier contact is on record. Do not claim that there was any.'
        )
      );
    } else if (lastDay.daysBetween(Date.today()) >= QUIET_DAYS) {
      reasons.add(
        new Reason(
          'Get back in touch. Fact: the last completed activity in Salesforce is from ' +
            PR_TextUtil.toDay(lastDay) +
            '.',
          'Our companies were last in touch in ' +
            PR_TextUtil.toMonth(lastDay) +
            '. Do not say that it was with this person.'
        )
      );
    }
  }
}
