# Agent Spec: Prospect_Research

## Purpose and scope

Helps a seller get ready for a first outreach: find the record, understand it,
choose a reason, and write the email. Out of scope: web research, sending email,
changing records, and working a lead after first contact.

- **Type:** `AgentforceEmployeeAgent`. It runs as the signed-in user.
- **Writes:** one, an open Task with the draft, only after confirmation.

## Subagents

```mermaid
%%{init: {'theme':'neutral'}}%%
graph TD
    R[agent_router] -->|"brief, questions, reasons"| A[research_record]
    R -->|"write, change or save an email"| B[draft_outreach]
    R -->|"greeting, unclear or out of scope"| O[off_topic]
    B -->|"seller changed the subject"| R
    R -.->|"answer pending"| B
```

The brief and the reasons share one subagent because they use the same data and
the same access. Drafting is separate because only it can save, and because it
must not see the full brief.

## Actions

| Subagent          | Action            | Target                                      | Inputs                                    | Outputs                                                          |
| ----------------- | ----------------- | ------------------------------------------- | ----------------------------------------- | ---------------------------------------------------------------- |
| both              | `find_record`     | `apex://PR_FindRecord`                      | `searchText`, `recordType`, `companyName` | `recordId`, `recordLabel`, `choices`                             |
| `research_record` | `build_brief`     | `apex://PR_BuildBrief`                      | `recordId`                                | `brief`, `reasons`, `people`                                     |
| `draft_outreach`  | `get_email_facts` | `apex://PR_BuildBrief`                      | `recordId`                                | `canEmail`, `emailBlock`, `emailFacts`, `contactNotes`, `people` |
| `draft_outreach`  | `write_draft`     | `generatePromptResponse://PR_OutreachDraft` | `facts`, `request`, `earlierDraft`        | `promptResponse`                                                 |
| `draft_outreach`  | `check_draft`     | `apex://PR_CheckDraft`                      | `recordId`, `draftText`                   | `emailSubject`, `emailBody`                                      |
| `draft_outreach`  | `save_draft`      | `apex://PR_SaveDraft`                       | `recordId`, `emailSubject`, `emailBody`   | `confirmation`, `taskId`                                         |

The Apex actions also return `isSuccess` and `errorMessage`. The script runs every
action. The model only picks the record, passes on what the seller asked for, and
decides what an answer means.

## Finding the record

- `PR_FindRecord` searches names, lead companies, email addresses and Ids. It
  returns a record only if exactly one matches; otherwise the agent shows the
  choices and asks.
- `last_record` and `last_choices` keep the names and Ids of the previous request,
  so "the second one" or "draft her an email" works. The data itself is cleared
  after each reply and fetched again.

## Reasons to reach out

Worked out in `PR_OutreachReasons`, always in this order, and only when the fact
exists:

| Reason                              | Record fact                                    |
| ----------------------------------- | ---------------------------------------------- |
| Check in on an overdue deal         | Open opportunity with a close date in the past |
| Help an open deal along             | Open opportunity that closes within 30 days    |
| Ask how things are going            | Opportunity won in the last 90 days            |
| Ask whether the need is still there | Opportunity lost 90 to 730 days ago            |
| Make a first contact                | No completed activity                          |
| Get back in touch                   | Last completed activity at least 60 days ago   |
| Introduce yourself                  | Contact or lead created in the last 30 days    |

The new-person reason comes last, so reason 2 of an account is also reason 2 of its
contacts. Each reason has a second, neutral version for the email, without names, stages or
amounts. Open cases and planned activity are shown as cautions, not as reasons.

## How a draft is saved

`confirm_step` controls the process. See
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

| Value            | Meaning                                                            |
| ---------------- | ------------------------------------------------------------------ |
| blank            | Nothing is waiting                                                 |
| `writing`        | A person or change was given; the script writes and checks a draft |
| `proposed`       | A checked draft is shown in this reply                             |
| `draft_outreach` | Waiting for the seller's answer                                    |
| `confirmed`      | The seller agreed; the script saves the stored draft               |
| `done`           | The save was tried. The reply repeats its result                   |
| `cancelled`      | The seller declined                                                |
| `changed`        | The seller asked for something else                                |

- The stored draft (`draft_subject`, `draft_body`, `draft_record_id`) is what was
  shown and what is saved. The model cannot change it.
- After a "no" or a change of subject the draft is kept, so the seller can come
  back to it. It is shown again, and needs a new yes, before it is saved.
- After a save the draft is cleared. If the save fails, it is kept to try again.
- If the model answers without choosing an action, the question is closed, so a
  later message cannot count as a yes.

## Rules checked in Apex

Before the seller sees a draft, and again before saving:

- The person is a contact or an open lead the seller can see.
- The person has not opted out of email, and the seller can read that setting.
- The draft has a subject and a text, and is not too long.
- No text is left in square brackets.
- It does not contain the number of an open case, or a case subject or deal name of
  12 characters or more, from the person or account.

Saving also refuses a draft that the seller already has as an open task for the
same person with the same text.

## Data

Account, Contact, Lead, Opportunity, Task, Event, Case and User (names of record
owners). All standard, all in user mode.
