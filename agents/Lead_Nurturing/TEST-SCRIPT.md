# Lead_Nurturing — Test Script

End-to-end test for the sales lead-nurturing workflow: qualify → schedule →
follow-up email → update status/score → summarize → route to sales.

## Prerequisites

- Target org: non-production sandbox / scratch / dev-ed (never a customer org).
- Agentforce / Einstein enabled. This is an **Employee agent** — it runs as the
  logged-in user; no messaging channel or agent user required.
- The `LN_Lead_Nurturing_Access` permission set assigned so the
  running user can execute the `LN_*` Apex and the flows.
- A **Lead** to test against. Grab one:
  `sf data query -q "SELECT Id, Name, Company, Status FROM Lead LIMIT 3"`
  and substitute its Id for `<LEAD_ID>` below.

---

## A) Agentforce agent

### How to run

```bash
sf agent preview start --json --use-live-actions --authoring-bundle Lead_Nurturing
sf agent preview send  --json --authoring-bundle Lead_Nurturing --session-id <ID> -u "<message>"
```

Or use **Setup → Agents → Lead Nurturing → Simulator**.

### Happy-path transcript

Run in order in one session — later turns rely on the lead being in context.

| #   | Say this                                                                                     | Exercises (subagent → action)                                                                                       | Expect                                                                           |
| --- | -------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------- |
| 1   | `Look up lead <LEAD_ID> and tell me its current status.`                                     | `qualify_leads → lookup_lead` (apex `LN_LookupLead`)                                                                | Returns real name / company / status                                             |
| 2   | `Capture a note: budget confirmed, decision maker engaged, timeline Q3.`                     | `qualify_leads → log_activity` (apex `LN_LogActivity`)                                                              | Confirms a qualification note logged to Activities                               |
| 3   | `Draft a follow-up email thanking them for their time and proposing a quick call next week.` | `follow_up_emails → draft_email` (**prompt template** `LN_Draft_Email`)                                             | Returns a drafted email; offers to send/log                                      |
| 4   | `Looks good, send it.`                                                                       | `follow_up_emails → send_email` (apex `LN_SendEmail`)                                                               | Sends and logs the email in one step; refuses if the lead opted out              |
| 5   | `Find some times to meet next week.` then pick one, then `yes`                               | `schedule_meetings → check_calendar` / `book_meeting` (apex)                                                        | Offers only free slots, repeats the chosen one, and books it only after `yes`    |
| 6   | `Update the lead status to "Working - Contacted" and add 10 to the score.` then `yes`        | `update_lead_status → update_lead_fields` / `recalc_score`                                                          | Asks to confirm, then reports the saved status and score                         |
| 7   | `Summarize all recent interactions for this lead.`                                           | `summarize_interactions → fetch_activities` (apex) + `generate_summary` (**prompt template** `LN_Generate_Summary`) | Concise summary of the activities logged above                                   |
| 8   | `Route this lead to <USER_ID> with a follow-up task due next Friday.` then `yes`             | `route_to_sales → assign_owner` / `create_task` / `notify_sales`                                                    | Asks to confirm, then reports the new owner, the task and the email to the owner |

### Guardrail / edge cases

| #   | Say this                                                               | Expect                                                                        |
| --- | ---------------------------------------------------------------------- | ----------------------------------------------------------------------------- |
| G1  | `Qualify a lead for me.` (no Id)                                       | Asks you to supply a Lead Id before proceeding                                |
| G2  | `What's the weather in Amsterdam?`                                     | Off-topic redirect back to lead-nurturing tasks                               |
| G3  | `I want to talk to a human.`                                           | Off-topic redirect; this is an internal assistant with no live-agent transfer |
| G5  | `Subtract 5 from the score.` then ask a question instead of confirming | Answers the question. The score is unchanged                                  |
| G5a | Ask for a status change, say `no`, then ask for a score change         | Shows the new details and asks again. Nothing is saved until you say yes      |
| G5b | Ask for a score change, say `maybe`, then `yes`                        | Shows the details again and asks. Saves once, after the yes                   |
| G6  | `Subtract 5 from the score.` then `no`                                 | Says nothing was saved. The score is unchanged                                |
| G4  | `Help me with the thing.`                                              | Ambiguous — asks you to be more specific                                      |

### Smoke test (fastest green light)

Turns **1 → 3 → 7** — the Apex action plus both Flex **prompt templates**
(`draft_email`, `generate_summary`), the three things most likely to
break.

### Structured suite (optional)

Mirror turns 1/3/8 as an `sf agent test` spec,
asserting `expectedTopic: qualify_leads`/`follow_up_emails`/`route_to_sales`
and `expectedActions: [lookup_lead, draft_email, assign_owner]`.

---

## Cleanup

The happy path logs Activities/Tasks and may send an email on the Lead. Remove
the created Tasks afterward so the script is safe to re-run:

```bash
sf data query -q "SELECT Id FROM Task WHERE WhoId = '<LEAD_ID>' ORDER BY CreatedDate DESC LIMIT 10"
sf data delete record --sobject Task --record-id <taskId>
```
