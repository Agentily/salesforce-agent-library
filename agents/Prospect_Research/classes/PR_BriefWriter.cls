/**
 * Writes the brief for one record as plain text: person, company, key people,
 * deals, activity, open support cases, and what is missing.
 */
public with sharing class PR_BriefWriter {
  private static final Integer MAX_ITEMS = 5;
  public static final Integer MAX_PEOPLE = 8;
  private static final String NOT_READABLE = '- Could not be read with your access';

  /** Everything known about one record. */
  public class Scope {
    public PR_PersonSelector.Person person;
    public Account profile;
    public Lead leadRecord;
    public String companyName;
    public List<PR_PersonSelector.Person> team;
    public List<Opportunity> deals;
    public List<PR_BriefSelector.ActivityItem> activities;
    public List<Case> openCases;
    public List<PR_OutreachReasons.Reason> reasons;
    public Set<String> unreadableParts;
    public List<String> missing = new List<String>();
  }

  /**
   * Writes the brief for one record.
   * @param scope Everything known about the record
   * @return The brief
   */
  public static String write(Scope scope) {
    List<String> lines = new List<String>{
      'TODAY: ' + PR_TextUtil.toDay(Date.today())
    };
    addPerson(lines, scope);
    addCompany(lines, scope);
    addTeam(lines, scope);
    addDeals(lines, scope);
    addActivities(lines, scope);
    addCases(lines, scope);
    addMissing(lines, scope);
    return String.join(lines, '\n');
  }

  private static void addPerson(List<String> lines, Scope scope) {
    if (scope.person == null) {
      return;
    }
    lines.add('PERSON:');
    lines.add('- ' + scope.person.kind + ': ' + scope.person.name);
    addValue(lines, scope, 'Job title', scope.person.title);
    addValue(lines, scope, 'Email', scope.person.email);
    addValue(lines, scope, 'Phone', scope.person.phone);
    String preferences = scope.person.describePreferences();
    lines.add(
      '- Contact preferences: ' +
      (preferences == '' ? 'no opt-outs recorded' : preferences)
    );
    if (scope.leadRecord != null) {
      addValue(lines, scope, 'Lead status', scope.leadRecord.Status);
      addValue(lines, scope, 'Lead source', scope.leadRecord.LeadSource);
    }
  }

  private static void addCompany(List<String> lines, Scope scope) {
    lines.add('COMPANY:');
    addValue(lines, scope, 'Name', scope.companyName);
    if (scope.profile != null) {
      addProfile(lines, scope, scope.profile, 'BillingCity', 'BillingCountry');
      addValue(lines, scope, 'Type', scope.profile.Type);
      addValue(
        lines,
        scope,
        'Annual revenue',
        (String) scope.profile.get('formattedRevenue')
      );
    } else if (scope.leadRecord != null) {
      addProfile(lines, scope, scope.leadRecord, 'City', 'Country');
    } else if (scope.unreadableParts.contains('company profile')) {
      lines.add(NOT_READABLE);
    }
  }

  private static void addProfile(
    List<String> lines,
    Scope scope,
    SObject profile,
    String cityField,
    String countryField
  ) {
    addValue(lines, scope, 'Industry', (String) profile.get('Industry'));
    addValue(lines, scope, 'Website', (String) profile.get('Website'));
    Object employees = profile.get('NumberOfEmployees');
    addValue(
      lines,
      scope,
      'Employees',
      employees == null ? null : String.valueOf(employees)
    );
    addValue(
      lines,
      scope,
      'Location',
      PR_TextUtil.joinFilled(
        new List<String>{
          (String) profile.get(cityField),
          (String) profile.get(countryField)
        }
      )
    );
    addValue(lines, scope, 'Description', (String) profile.get('Description'));
    addValue(
      lines,
      scope,
      'Record owner',
      (String) profile.getSObject('Owner')?.get('Name')
    );
  }

  private static void addTeam(List<String> lines, Scope scope) {
    if (scope.person?.kind == 'lead') {
      return;
    }
    lines.add('KEY PEOPLE (contacts on the account, newest first):');
    if (scope.unreadableParts.contains('key people')) {
      lines.add(NOT_READABLE);
      return;
    }
    if (scope.team.isEmpty()) {
      scope.missing.add('Contacts on the account');
    }
    for (Integer i = 0; i < scope.team.size() && i < MAX_PEOPLE; i++) {
      PR_PersonSelector.Person person = scope.team[i];
      lines.add(
        '- ' +
          PR_TextUtil.joinFilled(
            new List<String>{ person.name, person.title }
          ) +
          '. ' +
          person.describePreferences()
      );
    }
    addMore(lines, scope.team.size(), MAX_PEOPLE);
  }

  private static void addDeals(List<String> lines, Scope scope) {
    if (scope.person?.kind == 'lead') {
      return;
    }
    if (scope.unreadableParts.contains('deals')) {
      lines.add('DEALS:');
      lines.add(NOT_READABLE);
      return;
    }
    if (scope.deals.isEmpty()) {
      scope.missing.add('Past or open deals');
    }
    List<String> openDeals = new List<String>();
    List<String> wonDeals = new List<String>();
    List<String> lostDeals = new List<String>();
    for (Opportunity deal : scope.deals) {
      List<String> target = !deal.IsClosed
        ? openDeals
        : (deal.IsWon ? wonDeals : lostDeals);
      target.add(
        '- ' +
        PR_TextUtil.joinFilled(
          new List<String>{
            PR_TextUtil.toLine(deal.Name),
            deal.IsClosed ? null : 'stage ' + deal.StageName,
            (String) deal.get('formattedAmount') ?? 'no amount',
            'close date ' + PR_TextUtil.toDay(deal.CloseDate)
          }
        )
      );
    }
    addList(lines, 'OPEN DEALS', openDeals);
    addList(lines, 'WON DEALS', wonDeals);
    addList(lines, 'LOST DEALS', lostDeals);
  }

  private static void addActivities(List<String> lines, Scope scope) {
    if (
      scope.unreadableParts.contains('tasks') ||
      scope.unreadableParts.contains('events')
    ) {
      lines.add('ACTIVITY:');
      lines.add(NOT_READABLE);
      return;
    }
    List<String> doneItems = new List<String>();
    List<String> plannedItems = new List<String>();
    for (PR_BriefSelector.ActivityItem item : scope.activities) {
      List<String> target = item.isDone ? doneItems : plannedItems;
      target.add(
        '- ' +
          PR_TextUtil.toDay(item.day) +
          ': ' +
          item.kind +
          ' "' +
          item.subject +
          '"' +
          (item.personName == '' ? '' : ' with ' + item.personName)
      );
    }
    if (doneItems.isEmpty()) {
      scope.missing.add('Completed activity');
    }
    addList(lines, 'COMPLETED ACTIVITY', doneItems);
    addList(lines, 'PLANNED OR OPEN ACTIVITY', plannedItems);
  }

  private static void addCases(List<String> lines, Scope scope) {
    if (scope.person?.kind == 'lead') {
      return;
    }
    if (scope.unreadableParts.contains('support cases')) {
      lines.add('OPEN SUPPORT CASES:');
      lines.add(NOT_READABLE);
      return;
    }
    List<String> caseLines = new List<String>();
    for (Case openCase : scope.openCases) {
      caseLines.add(
        '- ' +
        PR_TextUtil.joinFilled(
          new List<String>{
            openCase.CaseNumber,
            PR_TextUtil.toLine(openCase.Subject),
            'status ' + openCase.Status,
            openCase.Priority == null ? null : 'priority ' + openCase.Priority,
            'opened ' + PR_TextUtil.toDay(openCase.CreatedDate.date())
          }
        )
      );
    }
    addList(lines, 'OPEN SUPPORT CASES (for the seller only)', caseLines);
  }

  private static void addMissing(List<String> lines, Scope scope) {
    lines.add('MISSING IN SALESFORCE:');
    lines.add(
      '- ' +
      (scope.missing.isEmpty()
        ? 'No gaps in the fields checked'
        : String.join(scope.missing, ', '))
    );
  }

  /** Adds "- label: value", or notes the value as missing. */
  private static void addValue(
    List<String> lines,
    Scope scope,
    String label,
    String value
  ) {
    if (String.isBlank(value)) {
      scope.missing.add(label);
    } else {
      lines.add('- ' + label + ': ' + PR_TextUtil.toLine(value));
    }
  }

  /** Adds a heading with the total, and the first few items. */
  private static void addList(
    List<String> lines,
    String heading,
    List<String> items
  ) {
    lines.add(heading + ': ' + items.size());
    for (Integer i = 0; i < items.size() && i < MAX_ITEMS; i++) {
      lines.add(items[i]);
    }
    addMore(lines, items.size(), MAX_ITEMS);
  }

  /**
   * Says how many entries were left out, if any.
   * @param lines Lines to add to
   * @param total Number of entries there are
   * @param shown Number of entries that fit
   */
  public static void addMore(List<String> lines, Integer total, Integer shown) {
    if (total > shown) {
      lines.add('- and ' + (total - shown) + ' more');
    }
  }
}
