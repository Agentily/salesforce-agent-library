/**
 * Backs Complaint_Handling action save_update: target "apex://CH_SaveUpdate".
 * Saves a confirmed status change, note or review flag. Checks every rule again.
 */
public with sharing class CH_SaveUpdate {
  private static final String NOT_SAVED = 'Nothing was saved. ';

  /** One request. */
  public class Request {
    @InvocableVariable(
      label='Complaint Id'
      description='Complaint Id returned by CH_CheckUpdate'
      required=true
    )
    public String complaintRef;
    @InvocableVariable(
      label='New Status'
      description='The status to set, or blank'
    )
    public String newStatus;
    @InvocableVariable(label='Note' description='The note to add, or blank')
    public String note;
    @InvocableVariable(
      label='Flag For Review'
      description='yes to flag the complaint for a person, or blank'
    )
    public String flagForReview;
    @InvocableVariable(
      label='Confirmed Summary'
      description='The exact text the user agreed to'
      required=true
    )
    public String confirmedSummary;
  }

  /** One result. */
  public class Result {
    @InvocableVariable(
      label='Message'
      description='What happened, to repeat to the user'
    )
    public String message = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess = false;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not work, to tell the user'
    )
    public String errorMessage = '';
  }

  /**
   * Saves confirmed changes.
   * @param requests What the agent asked for
   * @return One result for each request, in the same order
   */
  @InvocableMethod(
    label='CH Save Update'
    description='Save a confirmed status change, note or review flag on a complaint'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    List<CH_UpdateChecker.Order> orders = new List<CH_UpdateChecker.Order>();
    List<String> references = new List<String>();
    for (Request request : requests) {
      results.add(new Result());
      CH_UpdateChecker.Order item = new CH_UpdateChecker.Order();
      item.complaintRef = request.complaintRef;
      item.newStatus = request.newStatus;
      item.note = request.note;
      item.flagForReview = request.flagForReview;
      orders.add(item);
      references.add(request.complaintRef);
    }
    Savepoint beforeSave = Database.setSavepoint();
    try {
      CH_ComplaintFinder.lock(references);
      saveAll(requests, CH_UpdateChecker.check(orders), results);
    } catch (CH_TextRules.ComplaintException e) {
      failAll(results, NOT_SAVED + e.getMessage());
    } catch (QueryException e) {
      failAll(results, NOT_SAVED + CH_TextRules.UNAVAILABLE);
    } catch (DmlException e) {
      // Never keep a note without its status change, or the other way round.
      Database.rollback(beforeSave);
      failAll(results, NOT_SAVED + CH_TextRules.NOT_ACCEPTED);
    } catch (System.SecurityException e) {
      failAll(results, NOT_SAVED + CH_TextRules.UNAVAILABLE);
    }
    return results;
  }

  // All or nothing: if Salesforce refuses one record, none is saved.
  private static void saveAll(
    List<Request> requests,
    List<CH_UpdateChecker.Proposal> proposals,
    List<Result> results
  ) {
    List<CH_Complaint__c> records = new List<CH_Complaint__c>();
    List<CH_Complaint_Entry__c> notes = new List<CH_Complaint_Entry__c>();
    Set<Id> usedIds = new Set<Id>();
    for (Integer i = 0; i < proposals.size(); i++) {
      CH_UpdateChecker.Proposal proposal = proposals[i];
      if (proposal.errorMessage != '') {
        results[i].errorMessage = NOT_SAVED + proposal.errorMessage;
      } else if (proposal.summary != requests[i].confirmedSummary) {
        results[i].errorMessage =
          NOT_SAVED +
          'The complaint changed since you agreed. Please check the change again.';
      } else if (!usedIds.add(proposal.record.Id)) {
        results[i].errorMessage =
          NOT_SAVED +
          'Another change to this complaint is already being saved.';
      } else {
        if (proposal.newStatus != '' || proposal.isFlag) {
          records.add(toRecord(proposal));
        }
        if (proposal.note != '') {
          notes.add(
            new CH_Complaint_Entry__c(
              Complaint__c = proposal.record.Id,
              Type__c = 'Note',
              Details__c = proposal.note
            )
          );
        }
        results[i].isSuccess = true;
        results[i].message = describe(proposal);
      }
    }
    Database.update(records, true, AccessLevel.USER_MODE);
    Database.insert(notes, true, AccessLevel.USER_MODE);
  }

  private static CH_Complaint__c toRecord(CH_UpdateChecker.Proposal proposal) {
    CH_Complaint__c record = new CH_Complaint__c(Id = proposal.record.Id);
    if (proposal.newStatus != '') {
      record.Status__c = proposal.newStatus;
    }
    if (proposal.isFlag) {
      record.Needs_Person_Review__c = true;
    }
    return record;
  }

  private static String describe(CH_UpdateChecker.Proposal proposal) {
    List<String> parts = new List<String>();
    if (proposal.newStatus != '') {
      parts.add('The status is now ' + proposal.newStatus + '.');
    }
    if (proposal.note != '') {
      parts.add('The note was added.');
    }
    if (proposal.isFlag) {
      parts.add(
        'It is flagged for a person to review. ' +
        CH_UpdateChecker.getReviewContact()
      );
    }
    return 'Saved on ' +
      proposal.record.Name +
      '. ' +
      String.join(parts, ' ') +
      ' Nothing was sent to the customer.';
  }

  private static void failAll(List<Result> results, String errorMessage) {
    for (Result result : results) {
      result.isSuccess = false;
      result.message = '';
      result.errorMessage = errorMessage;
    }
  }
}
