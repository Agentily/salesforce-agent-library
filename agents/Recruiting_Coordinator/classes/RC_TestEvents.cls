/** Reads calendar events for the tests, also those a recruiter can't open. */
@IsTest
public without sharing class RC_TestEvents {
  /**
   * Reads all events of a test.
   * @return Events with the fields the tests check
   */
  public static List<Event> read() {
    return [
      SELECT OwnerId, WhatId, Subject, ShowAs, StartDateTime, EndDateTime
      FROM Event
      WITH SYSTEM_MODE
      LIMIT 1000
    ];
  }
}
