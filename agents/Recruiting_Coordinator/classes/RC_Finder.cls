/**
 * Finds the application, opening, interviewer or interview a user means. Reads as
 * the user. Never guesses: if more than one fits, it returns the choices as the
 * reason. It matches names and numbers only, never a description of a person.
 */
public with sharing class RC_Finder {
  private static final Integer MAX_CHOICES = 5;
  private static final Integer MAX_MATCHES = 2000;
  private static final Integer MIN_LENGTH = 2;
  private static final Integer NUMBER_LENGTH = 5;
  private static final Pattern NUMBERED = Pattern.compile(
    '(?i)(APP|INT)[- ]?0*(\\d{1,9})'
  );

  /** The record found, or why there is none. */
  public class Match {
    public SObject record;
    public String errorMessage = '';
  }

  /** One record that may be meant. */
  private class Candidate {
    private SObject record;
    private String code;
    private String name;
    private String label;

    private Candidate(SObject record, String code, String name, String label) {
      this.record = record;
      this.code = code;
      this.name = name ?? '';
      this.label = label;
    }
  }

  /** What was asked for, sorted by kind. */
  private class Search {
    private Set<Id> recordIds = new Set<Id>();
    private Set<String> codes = new Set<String>();
    private Set<String> exactNames = new Set<String>();
    private Set<String> namePatterns = new Set<String>();

    private Search(List<String> references, SObjectType wantedType) {
      for (String reference : references) {
        String wanted = RC_Rules.tidy(reference);
        if (isIdOf(wanted, wantedType)) {
          recordIds.add((Id) wanted);
        } else if (wanted.length() >= MIN_LENGTH) {
          codes.add(toCode(wanted));
          exactNames.add(wanted);
          namePatterns.add('%' + escapeWildcards(wanted) + '%');
        }
      }
    }

    private Boolean isEmpty() {
      return recordIds.isEmpty() && exactNames.isEmpty();
    }
  }

  /**
   * Finds applications by number, record Id or candidate name.
   * @param references What the user said, one for each application
   * @return One match for each reference, in the same order
   */
  public static List<Match> findApplications(List<String> references) {
    Search wanted = new Search(references, RC_Application__c.SObjectType);
    Map<Id, RC_Application__c> found = new Map<Id, RC_Application__c>();
    if (!wanted.isEmpty()) {
      // Exact matches are read apart, so that the limit can't cut them off.
      found.putAll(
        [
          SELECT
            Name,
            Candidate_Name__c,
            Stage__c,
            Stage_Changed_On__c,
            Received_On__c,
            Decision__c,
            Coordination_Notes__c,
            Job_Opening__c,
            Job_Opening__r.Name,
            Job_Opening__r.Status__c
          FROM RC_Application__c
          WHERE
            Id IN :wanted.recordIds
            OR Name IN :wanted.codes
            OR Candidate_Name__c IN :wanted.exactNames
          WITH USER_MODE
          ORDER BY Name
          LIMIT :MAX_MATCHES
        ]
      );
      found.putAll(
        [
          SELECT
            Name,
            Candidate_Name__c,
            Stage__c,
            Stage_Changed_On__c,
            Received_On__c,
            Decision__c,
            Coordination_Notes__c,
            Job_Opening__c,
            Job_Opening__r.Name,
            Job_Opening__r.Status__c
          FROM RC_Application__c
          WHERE Candidate_Name__c LIKE :wanted.namePatterns
          WITH USER_MODE
          ORDER BY Name
          LIMIT :MAX_MATCHES
        ]
      );
    }
    List<Candidate> candidates = new List<Candidate>();
    for (RC_Application__c item : found.values()) {
      candidates.add(
        new Candidate(
          item,
          item.Name,
          item.Candidate_Name__c,
          item.Name +
            ' (' +
            item.Candidate_Name__c +
            ', ' +
            item.Job_Opening__r.Name +
            ', ' +
            item.Stage__c +
            ')'
        )
      );
    }
    return chooseAll(
      references,
      candidates,
      RC_Application__c.SObjectType,
      'application'
    );
  }

  /**
   * Finds openings by title or record Id.
   * @param references What the user said, one for each opening
   * @return One match for each reference, in the same order
   */
  public static List<Match> findOpenings(List<String> references) {
    Search wanted = new Search(references, RC_Job_Opening__c.SObjectType);
    List<Candidate> candidates = new List<Candidate>();
    if (!wanted.isEmpty()) {
      for (RC_Job_Opening__c item : [
        SELECT
          Name,
          Status__c,
          Location__c,
          Work_Arrangement__c,
          Employment_Type__c,
          Closing_Date__c
        FROM RC_Job_Opening__c
        WHERE Id IN :wanted.recordIds OR Name LIKE :wanted.namePatterns
        WITH USER_MODE
        ORDER BY Name, Id
        LIMIT :MAX_MATCHES
      ]) {
        candidates.add(
          new Candidate(
            item,
            null,
            item.Name,
            item.Name +
              (item.Location__c == null ? '' : ', ' + item.Location__c) +
              ', ' +
              item.Status__c +
              ' (' +
              item.Id +
              ')'
          )
        );
      }
    }
    return chooseAll(
      references,
      candidates,
      RC_Job_Opening__c.SObjectType,
      'job opening'
    );
  }

  /**
   * Finds interviewers: active employees, by name or record Id, or "me".
   * @param references What the user said, one for each interviewer
   * @return One match for each reference, in the same order
   */
  public static List<Match> findInterviewers(List<String> references) {
    List<String> names = new List<String>();
    for (String reference : references) {
      names.add(
        RC_Rules.tidy(reference).equalsIgnoreCase('me')
          ? UserInfo.getUserId()
          : reference
      );
    }
    Search wanted = new Search(names, User.SObjectType);
    List<Candidate> candidates = new List<Candidate>();
    if (!wanted.isEmpty()) {
      for (User person : [
        SELECT Name, Title, TimeZoneSidKey
        FROM User
        WHERE
          IsActive = TRUE
          AND UserType = 'Standard'
          AND (Id IN :wanted.recordIds
          OR Name LIKE :wanted.namePatterns)
        WITH USER_MODE
        ORDER BY Name, Id
        LIMIT :MAX_MATCHES
      ]) {
        candidates.add(
          new Candidate(
            person,
            null,
            person.Name,
            person.Name +
              (person.Title == null ? '' : ', ' + person.Title) +
              ' (' +
              person.Id +
              ')'
          )
        );
      }
    }
    return chooseAll(names, candidates, User.SObjectType, 'interviewer');
  }

  /**
   * Finds interviews by number or record Id, or the coming interview of an application.
   * @param references What the user said, one for each interview
   * @return One match for each reference, in the same order
   */
  public static List<Match> findInterviews(List<String> references) {
    Search wanted = new Search(references, RC_Interview__c.SObjectType);
    Set<Id> applicationIds = new Set<Id>();
    List<Match> applications = findApplications(references);
    for (Match item : applications) {
      if (item.record != null) {
        applicationIds.add(item.record.Id);
      }
    }
    List<Candidate> candidates = new List<Candidate>();
    Map<Id, List<Candidate>> comingByApplication = new Map<Id, List<Candidate>>();
    for (RC_Interview__c item : readInterviews(wanted, applicationIds)) {
      Candidate entry = new Candidate(
        item,
        item.Name,
        null,
        item.Name +
          ' (' +
          RC_Rules.formatPeriod(
            item.Start_Time__c,
            item.End_Time__c,
            item.Time_Zone__c
          ) +
          ')'
      );
      candidates.add(entry);
      if (
        item.Status__c == RC_Rules.SCHEDULED &&
        item.Start_Time__c > RC_Rules.getNow()
      ) {
        if (!comingByApplication.containsKey(item.Application__c)) {
          comingByApplication.put(item.Application__c, new List<Candidate>());
        }
        comingByApplication.get(item.Application__c).add(entry);
      }
    }
    List<Match> matches = chooseAll(
      references,
      candidates,
      RC_Interview__c.SObjectType,
      'interview'
    );
    for (Integer i = 0; i < matches.size(); i++) {
      String reference = RC_Rules.tidy(references[i]);
      if (
        matches[i].record != null ||
        reference.length() < MIN_LENGTH ||
        toCode(reference).startsWith('INT-') ||
        isIdOf(reference, RC_Interview__c.SObjectType)
      ) {
        continue;
      }
      if (applications[i].record == null) {
        matches[i].errorMessage = applications[i].errorMessage;
      } else {
        matches[i] = pick(
          comingByApplication.get(applications[i].record.Id) ??
            new List<Candidate>(),
          ((RC_Application__c) applications[i].record).Name +
          ' has no coming interview.',
          'interview'
        );
      }
    }
    return matches;
  }

  private static List<RC_Interview__c> readInterviews(
    Search wanted,
    Set<Id> applicationIds
  ) {
    if (wanted.isEmpty()) {
      return new List<RC_Interview__c>();
    }
    return [
      SELECT
        Name,
        Status__c,
        Start_Time__c,
        End_Time__c,
        Time_Zone__c,
        Format__c,
        Event_Id__c,
        Interviewer__c,
        Interviewer__r.Name,
        Interviewer__r.TimeZoneSidKey,
        Application__c,
        Application__r.Name,
        Application__r.Candidate_Name__c,
        Application__r.Stage__c,
        Application__r.Job_Opening__r.Name,
        Application__r.Job_Opening__r.Status__c
      FROM RC_Interview__c
      WHERE
        Id IN :wanted.recordIds
        OR Name IN :wanted.codes
        OR Application__c IN :applicationIds
      WITH USER_MODE
      ORDER BY Start_Time__c, Name
      LIMIT :MAX_MATCHES
    ];
  }

  private static List<Match> chooseAll(
    List<String> references,
    List<Candidate> candidates,
    SObjectType wantedType,
    String noun
  ) {
    List<Match> matches = new List<Match>();
    for (String reference : references) {
      String wanted = RC_Rules.tidy(reference);
      if (wanted.length() < MIN_LENGTH) {
        Match missing = new Match();
        missing.errorMessage = 'Which ' + noun + '? Give a name or a number.';
        matches.add(missing);
      } else {
        matches.add(choose(wanted, candidates, wantedType, noun));
      }
    }
    return matches;
  }

  private static Match choose(
    String wanted,
    List<Candidate> candidates,
    SObjectType wantedType,
    String noun
  ) {
    List<Candidate> exact = new List<Candidate>();
    List<Candidate> partial = new List<Candidate>();
    Boolean isRecordId = isIdOf(wanted, wantedType);
    String code = toCode(wanted);
    for (Candidate item : candidates) {
      if (
        isRecordId
          ? item.record.Id == (Id) wanted
          : item.code == code || item.name.equalsIgnoreCase(wanted)
      ) {
        exact.add(item);
      } else if (!isRecordId && item.name.containsIgnoreCase(wanted)) {
        partial.add(item);
      }
    }
    return pick(
      exact.isEmpty() ? partial : exact,
      'No ' +
        noun +
        ' with that name or number was found among those you can see.',
      noun
    );
  }

  private static Match pick(
    List<Candidate> fitting,
    String notFound,
    String noun
  ) {
    Match result = new Match();
    if (fitting.size() == 1) {
      result.record = fitting[0].record;
    } else if (fitting.isEmpty()) {
      result.errorMessage = notFound;
    } else {
      List<String> choices = new List<String>();
      for (Integer i = 0; i < Math.min(MAX_CHOICES, fitting.size()); i++) {
        choices.add(fitting[i].label);
      }
      result.errorMessage =
        'More than one ' +
        noun +
        ' fits: ' +
        String.join(choices, '; ') +
        (fitting.size() > MAX_CHOICES ? '; and others' : '') +
        '. Which one?';
    }
    return result;
  }

  /** Turns "app 12" into APP-00012. Other text comes back in capitals. */
  private static String toCode(String value) {
    Matcher parts = NUMBERED.matcher(value);
    return parts.matches()
      ? parts.group(1).toUpperCase() +
        '-' +
        parts.group(2).leftPad(NUMBER_LENGTH, '0')
      : value.toUpperCase();
  }

  private static Boolean isIdOf(String value, SObjectType wantedType) {
    return value instanceof Id && ((Id) value).getSobjectType() == wantedType;
  }

  private static String escapeWildcards(String value) {
    return value.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_');
  }
}
