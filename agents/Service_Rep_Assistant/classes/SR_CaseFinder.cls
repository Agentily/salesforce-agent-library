/** Turns a case Id or case number into the Id of a case the user can see. */
public with sharing class SR_CaseFinder {
  /** Message is safe to show the user. */
  public class CaseException extends Exception {
  }

  /** Finds the case. Throws CaseException when there is none the user can see. */
  public static Id find(String caseRef) {
    String ref = caseRef == null ? '' : caseRef.trim().removeStart('#').trim();
    if (ref == '') {
      throw new CaseException('Enter a case Id or case number.');
    }
    List<Case> found = new List<Case>();
    if (ref.isNumeric()) {
      String caseNumber = ref.leftPad(8, '0');
      found = [
        SELECT Id
        FROM Case
        WHERE CaseNumber = :caseNumber
        WITH USER_MODE
        LIMIT 1
      ];
    } else if (
      ref instanceof Id &&
      Id.valueOf(ref).getSobjectType() == Schema.Case.SObjectType
    ) {
      found = [SELECT Id FROM Case WHERE Id = :ref WITH USER_MODE LIMIT 1];
    }
    if (found.isEmpty()) {
      throw new CaseException(
        'No case matches "' + ref.left(40) + '", or you cannot see it.'
      );
    }
    return found[0].Id;
  }
}
