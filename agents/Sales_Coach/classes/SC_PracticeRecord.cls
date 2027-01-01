/** One assessed practice call. Input of both prepare_save and save_session. */
public with sharing class SC_PracticeRecord {
  @InvocableVariable(
    label='Scenario Key'
    description='Key of the scenario that was practised'
    required=true
  )
  public String scenarioKey;
  @InvocableVariable(
    label='Practice Id'
    description='Identifies the practice call, from SC Start Practice'
    required=true
  )
  public String practiceId;
  @InvocableVariable(
    label='Transcript'
    description='The log of the call. Used to check the ratings again; never saved.'
    required=true
  )
  public String transcript;
  @InvocableVariable(
    label='Ratings'
    description='Checked ratings from SC Assess Call'
    required=true
  )
  public String ratings;
  @InvocableVariable(label='Strength' description='What went well, as shown')
  public String strength;
  @InvocableVariable(
    label='Next Step'
    description='What to try next time, as shown'
  )
  public String nextStep;
  @InvocableVariable(
    label='Save Scope'
    description='full, or levels to leave out the written feedback'
    required=true
  )
  public String saveScope;
  @InvocableVariable(
    label='Confirmed Proposal'
    description='The exact text the seller agreed to. Needed only to save.'
  )
  public String confirmedProposal;
}
