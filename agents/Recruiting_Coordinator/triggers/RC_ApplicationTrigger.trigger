/** Keeps the date of the last stage change, so that waiting time can be worked out. */
trigger RC_ApplicationTrigger on RC_Application__c(
  before insert,
  before update
) {
  RC_StageClock.stamp(Trigger.new, Trigger.oldMap);
}
