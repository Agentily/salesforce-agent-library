/**
 * Backs Recruiting_Coordinator action list_applications: target "apex://RC_ListApplications".
 * Lists applications by stage, or those that have waited too long in one stage. The
 * order follows dates only. Shows no notes, so that nothing invites a comparison. Read-only.
 */
public with sharing class RC_ListApplications {
  private static final Integer LISTED = 25;
  private static final Integer MAX_ROWS = 5000;

  /** What one request asks for, after checking. */
  private class Filter {
    private Id openingId;
    private String openingName;
    private List<String> stages;
    private Boolean isWaitingOnly;
    private String errorMessage = '';
  }

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Opening'
      description='Title or record Id of a job opening, or blank for all'
    )
    public String opening;
    @InvocableVariable(
      label='Stage'
      description='One stage, or blank for every open stage'
    )
    public String stage;
    @InvocableVariable(
      label='Waiting Only'
      description='yes to list only applications that have waited too long in their stage'
    )
    public String waitingOnly;
  }

  /** The answer to one request. */
  public class Result {
    @InvocableVariable(
      label='Applications'
      description='Counts by stage and the applications, ready to show'
    )
    public String applications = '';
    @InvocableVariable(
      label='Is Success'
      description='Whether the data was read'
    )
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why the data could not be read'
    )
    public String errorMessage = '';
  }

  /**
   * Lists applications.
   * @param requests Which applications are wanted
   * @return One result for each request
   */
  @InvocableMethod(
    label='RC List Applications'
    description='List applications by stage, or those waiting too long, in date order (read-only)'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<Filter> filters;
    List<RC_Application__c> applications;
    try {
      filters = toFilters(requests);
      applications = load(filters);
    } catch (QueryException noAccess) {
      applications = null;
    }
    for (Integer i = 0; i < requests.size(); i++) {
      Result result = new Result();
      if (applications == null) {
        result.errorMessage = RC_Rules.UNAVAILABLE;
      } else if (filters[i].errorMessage != '') {
        result.errorMessage = filters[i].errorMessage;
      } else {
        result.applications = describeAll(filters[i], applications);
        result.isSuccess = true;
      }
      results.add(result);
    }
    return results;
  }

  private static List<Filter> toFilters(List<Request> requests) {
    List<String> openingNames = new List<String>();
    for (Request request : requests) {
      openingNames.add(request.opening);
    }
    List<RC_Finder.Match> openings = RC_Finder.findOpenings(openingNames);
    List<Filter> filters = new List<Filter>();
    for (Integer i = 0; i < requests.size(); i++) {
      Filter item = new Filter();
      if (RC_Rules.tidy(requests[i].opening) != '') {
        item.openingId = openings[i].record?.Id;
        item.openingName = (String) openings[i].record?.get('Name');
        item.errorMessage = openings[i].errorMessage;
      }
      item.isWaitingOnly = RC_Rules.tidy(requests[i].waitingOnly)
        .equalsIgnoreCase('yes');
      item.stages = toStages(requests[i].stage);
      if (item.stages.isEmpty()) {
        item.errorMessage =
          'The stages are: ' +
          String.join(RC_Rules.OPEN_STAGES, ', ') +
          ', ' +
          String.join(RC_Rules.CLOSED_STAGES, ', ') +
          '.';
      }
      filters.add(item);
    }
    return filters;
  }

  private static List<String> toStages(String stage) {
    String wanted = RC_Rules.tidy(stage);
    if (wanted == '') {
      return RC_Rules.OPEN_STAGES;
    }
    List<String> allStages = new List<String>(RC_Rules.OPEN_STAGES);
    allStages.addAll(RC_Rules.CLOSED_STAGES);
    for (String known : allStages) {
      if (known.equalsIgnoreCase(wanted)) {
        return new List<String>{ known };
      }
    }
    return new List<String>();
  }

  private static List<RC_Application__c> load(List<Filter> filters) {
    Set<String> stages = new Set<String>();
    Set<Id> openingIds = new Set<Id>();
    Boolean isForAllOpenings = false;
    for (Filter item : filters) {
      if (item.errorMessage == '') {
        stages.addAll(item.stages);
        openingIds.add(item.openingId);
        isForAllOpenings = isForAllOpenings || item.openingId == null;
      }
    }
    Set<String> stagesForAll = isForAllOpenings ? stages : new Set<String>();
    return [
      SELECT
        Name,
        Candidate_Name__c,
        Stage__c,
        Stage_Changed_On__c,
        Received_On__c,
        Job_Opening__c,
        Job_Opening__r.Name
      FROM RC_Application__c
      WHERE
        Stage__c IN :stages
        AND (Job_Opening__c IN :openingIds
        OR Stage__c IN :stagesForAll)
      WITH USER_MODE
      ORDER BY Stage_Changed_On__c ASC NULLS LAST, Name
      LIMIT :MAX_ROWS
    ];
  }

  private static String describeAll(
    Filter wanted,
    List<RC_Application__c> applications
  ) {
    Date today = RC_Rules.getToday();
    Integer limitDays = RC_Rules.getWaitingDays();
    Map<String, Integer> totals = new Map<String, Integer>();
    for (String stage : wanted.stages) {
      totals.put(stage, 0);
    }
    List<String> lines = new List<String>();
    Integer total = 0;
    for (RC_Application__c item : applications) {
      Integer days = item.Stage_Changed_On__c == null
        ? 0
        : item.Stage_Changed_On__c.daysBetween(today);
      if (
        !totals.containsKey(item.Stage__c) ||
        (wanted.openingId != null &&
        item.Job_Opening__c != wanted.openingId) ||
        (wanted.isWaitingOnly && days <= limitDays)
      ) {
        continue;
      }
      total++;
      totals.put(item.Stage__c, totals.get(item.Stage__c) + 1);
      if (total <= LISTED) {
        lines.add(
          '- ' +
            item.Name +
            ', ' +
            item.Candidate_Name__c +
            ', ' +
            item.Job_Opening__r.Name +
            ', stage ' +
            item.Stage__c +
            ' since ' +
            RC_Rules.formatDate(item.Stage_Changed_On__c) +
            ' (' +
            RC_Rules.formatDays(days) +
            '), received ' +
            RC_Rules.formatDate(item.Received_On__c)
        );
      }
    }
    List<String> counts = new List<String>();
    for (String stage : wanted.stages) {
      counts.add(stage + ' ' + totals.get(stage));
    }
    List<String> heading = new List<String>{
      'Today: ' +
      RC_Clock.formatDate(today) +
      '.',
      (wanted.isWaitingOnly
        ? 'Applications in the same stage for more than ' +
          RC_Rules.formatDays(limitDays)
        : 'Applications') +
      (wanted.openingName == null ? '' : ' for ' + wanted.openingName) +
      ', among those you can see: ' +
      total +
      '.',
      'By stage: ' +
      String.join(counts, ', ') +
      '.',
      'Longest in the same stage first. ' + RC_Rules.NEUTRAL_ORDER
    };
    heading.addAll(lines);
    if (total > LISTED) {
      heading.add(
        'Only the first ' +
          LISTED +
          ' are listed. Name an opening or a stage to see others.'
      );
    }
    if (applications.size() == MAX_ROWS) {
      heading.add(
        'Warning: there are too many applications to count them all.'
      );
    }
    return String.join(heading, '\n');
  }
}
