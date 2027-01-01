/** Dates an approval, so that the partner can be told when it expires. */
trigger DR_RegistrationTrigger on DR_Deal_Registration__c(
  before insert,
  before update
) {
  DR_ExpiryDates.setOnApproval(Trigger.new, Trigger.oldMap);
}
