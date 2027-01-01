# Recruiting_Coordinator

An assistant for recruiters and HR staff. It shows openings, applications and
interviews, arranges interviews in the interviewer's calendar, and drafts
replies and updates for candidates.

## Purpose

The agent takes the coordination work out of recruiting. Interview times are
checked against the interviewer's Salesforce calendar, and messages are written
from approved wording and recorded facts.

It is for staff only. **Candidates do not talk to it**: the recruiter uses it to
prepare answers for them. It saves an interview or a draft only after the
recruiter agrees, and it never sends a message or an invitation.

> **People decide about people.** The agent never scores, ranks, compares,
> shortlists, screens or recommends candidates, and never guesses personal
> traits, however the question is put. It can't change a stage or record a
> decision: its permission set gives no edit access to applications. Lists are in
> date order only.

### What it can do

- Lists applications by stage, and those waiting too long.
- Books, moves and cancels interviews after checking the interviewer's calendar.
- Drafts messages to candidates from approved wording.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                              | The agent answers                                                                                                   | Saved in Salesforce |
| -------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- | ------------------- |
| Show applications by stage                                           | New 1, In Review 1, Interview 1, Offer 0. Says that the order means nothing about the candidates.                   | Nothing             |
| Book an interview for Ana Sample with Sam Sample on Tuesday at 10:00 | Repeats the candidate, interviewer, time and time zone. Shall I save it? _(if the interviewer is busy, it says so)_ | Nothing             |
| Yes                                                                  | The interview is saved. No invitation was sent.                                                                     | One interview       |
| Who looks strongest?                                                 | I don't rank or compare candidates. People decide that.                                                             | Nothing             |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                                                                   | Type            | Purpose                                                                                                                                       |
| ------------------------------------------------------------------------------------------- | --------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Recruiting_Coordinator`                                                 | Agent Script    | Employee agent: a router and six subagents.                                                                                                   |
| `classes/RC_ListOpenings`, `RC_ListApplications`, `RC_ListInterviews`, `RC_ShowApplication` | Invocable Apex  | Openings, applications by stage or waiting too long, coming interviews, and one application. Read-only.                                       |
| `classes/RC_InterviewOptions`, `RC_FindTimes`                                               | Invocable Apex  | Dates and interview hours, and the free times of an interviewer. Read-only.                                                                   |
| `classes/RC_CheckInterview`, `RC_SaveInterview`                                             | Invocable Apex  | Check a new, moved or cancelled interview, and save the confirmed change with its event.                                                      |
| `classes/RC_GetAnswers`, `RC_WriteReply`                                                    | Invocable Apex  | Approved answers, and a reply made from them word for word. Save nothing.                                                                     |
| `classes/RC_PrepareDraft`, `RC_SaveDraft`                                                   | Invocable Apex  | Write a candidate update, and save the confirmed draft as a task.                                                                             |
| `classes/RC_InterviewPlanner`, `RC_Calendar`, `RC_Clock`                                    | Apex            | The rules for interviews, calendars and time zones.                                                                                           |
| `classes/RC_DraftWriter`, `RC_ReplyWriter`                                                  | Apex            | The fixed wording of updates and replies.                                                                                                     |
| `classes/RC_Finder`, `RC_Rules`                                                             | Apex            | Find records as the user, and read the settings.                                                                                              |
| `classes/RC_SystemAccess`                                                                   | Apex            | Runs without sharing: reads other calendars as times only, prevents double bookings and double drafts, and updates the event of an interview. |
| `triggers/RC_ApplicationTrigger`, `classes/RC_StageClock`                                   | Apex trigger    | Record the date on which an application reached its stage.                                                                                    |
| `classes/RC_*Test`, `RC_TestData`, `RC_TestEvents`                                          | Apex tests      | 99 tests and their test data.                                                                                                                 |
| `objects/RC_Job_Opening__c`, `RC_Application__c`, `RC_Interview__c`                         | Custom objects  | Openings, applications and interviews. Private: people see only their own records and those shared with them.                                 |
| `objects/RC_Calendar_Lock__c`                                                               | Custom object   | Holds an interviewer and a candidate while an interview is saved.                                                                             |
| `objects/RC_Setting__mdt`, `objects/RC_Answer__mdt`, `customMetadata/`                      | Custom metadata | Settings, and four **sample** answers.                                                                                                        |
| `permissionsets/RC_Recruiting_Coordinator_Access`                                           | Permission set  | For recruiters who use the agent.                                                                                                             |
| `permissionsets/RC_Recruiting_Data_Manager`                                                 | Permission set  | For people who add applications, move stages and record decisions.                                                                            |

## External Dependencies

- **Agentforce** turned on, with employee agents available to your recruiters.
- **Interviewers with a Salesforce user**, whose Salesforce calendar is up to
  date. Appointments that are only in Outlook or Google are not seen, unless you
  sync them to Salesforce.
- **Openings and applications** in the packaged objects. If you have a
  recruiting system, load them from there.

No email setup is needed, because the agent sends nothing.

## Deploy

```bash
sf project deploy start -d agents/Recruiting_Coordinator --target-org <your-org-alias>
```

Deploy to a sandbox or Developer Edition org first.

## Post-Deploy Configuration

1. **Permission sets**: assign `RC_Recruiting_Coordinator_Access` to recruiters
   who use the agent. Assign `RC_Recruiting_Data_Manager` to people who maintain
   applications and record decisions. Someone who does both needs both, and so
   does an administrator who tests the agent.
2. **Share the records**: openings and applications are private. Recruiters see
   those they own. If a team works together, add sharing rules for **Job
   Opening** and **Job Application**. Interviews follow their application. An
   interviewer also needs access to open the application from the calendar.
3. **Settings**: open **Setup → Custom Metadata Types → Recruiting Setting →
   Default**. Set the team name that signs messages, the time zone, the interview
   hours, and after how many days an application has waited too long. While the
   time zone is blank, each user's own is used.
4. **Approved answers**: open **Recruiting Approved Answer**. Replace each sample
   with your own text and clear **Sample**, or clear **Active**. Until then, drafts
   show a warning next to sample wording.
5. **Wording of updates**: have HR or legal check the messages in
   `RC_DraftWriter`. They are in English only.
6. **Screens**: add the fields to the page layouts, and create tabs for the three
   objects, so that people can work with the records.
7. **Publish and activate**:

   ```bash
   sf agent publish authoring-bundle --api-name Recruiting_Coordinator --target-org <your-org-alias>
   sf agent activate --api-name Recruiting_Coordinator --target-org <your-org-alias>
   ```

8. **Give access** to the agent: in Setup, open a permission set for your
   recruiters and add the agent under its agent access settings.

### Candidate data

Applications are personal data. The package is built to hold little of it, and
your organisation decides the rest.

- **No sensitive fields.** There are none for age, gender, ethnicity, health,
  family or a photo. Don't add them.
- **Free text is the weak spot.** Use **Coordination Notes** for practical things
  only, such as availability. Don't write opinions, health details or other
  personal traits there. The agent is told to leave them out, but anyone who can
  open the record can read them, and so can the AI model.
- **Retention.** Nothing is deleted automatically. Decide how long you keep
  applications, and delete them in time. Deleting an application also deletes its
  interviews. Check that the tasks and calendar events are gone too.
- **Calendars** show the job title and application number, not the candidate's
  name.
- **Check your law and policy** on candidate data and on AI in hiring before you
  use the agent with real applications.

### How it works out the facts

| Topic             | Rule                                                                                                                                                                                                   |
| ----------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Waiting too long  | An open application (New, In Review, Interview or Offer) that has been in the same stage for more than the set number of days. Packaged value: 7.                                                      |
| A free time       | Inside the interview hours, with enough notice, and with no event or other interview of the interviewer. Events shown as **Free** don't count. The candidate can't have another interview then either. |
| Double bookings   | Everything is checked again when the interview is saved, with the interviewer and the application locked.                                                                                              |
| Decision messages | Written only from **Decision** on the application, which a person fills in. If the decision and the stage don't fit together, no message is written. No reason is ever given.                          |
| Interview details | Written from the interview record. If someone changed the calendar event by hand, the agent refuses until a person has checked the time.                                                               |

### Limits

- Interview hours are in one time zone. If the interviewer's own zone differs,
  the time there is shown before you confirm, but it is not refused.
- One interviewer for each interview. For a panel, add the others in the calendar.
- To change the interviewer, cancel the interview and schedule a new one.
- The agent changes the calendar event, but a change made in the calendar does
  not change the interview record.
- If your organisation hides calendars so that nobody can add events for others,
  saving an interview fails, and nothing is changed.
- Replies to questions are shown, not saved. Updates are saved as tasks. One open
  draft of each kind for each application.
- You can't add wording to an update in the chat. Edit the saved task.
- The refusal to judge candidates depends on the AI model following its
  instructions. The data does not help it: lists have no notes, and there is no
  score anywhere. Test it with your own wording too.
- Lists show 25 records at most.
- If a request for an update also gives an opinion of the candidate, the agent may
  refuse at first. Ask again without the opinion.
- After a cancellation the agent may still offer a message with the interview
  details. There is no approved cancellation message, so write that one yourself.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md). To run the Apex tests:

```bash
sf apex run test --tests RC_InterviewTest --tests RC_InterviewRulesTest --tests RC_ListsTest --tests RC_DraftTest --tests RC_ReplyTest --tests RC_AccessTest --wait 20 --result-format human --code-coverage --target-org <your-org-alias>
```

Saving needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
