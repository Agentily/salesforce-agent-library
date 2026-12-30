# Agent Spec: Service_Rep_Assistant

## Purpose & Scope

Helps a service rep handle one case faster: understand it, decide what to do
next, and write the reply. Out of scope: sending messages, changing case fields,
closing cases and searching a queue.

- **Type:** `AgentforceEmployeeAgent`. Runs as the signed-in user.
- **Writes:** one, an internal case comment, only after confirmation.

## Subagent Map

```mermaid
%%{init: {'theme':'neutral'}}%%
graph TD
    R[agent_router] -->|"summarize, or a question about the case"| A[summarize_case]
    R -->|"what next, similar or earlier cases"| B[suggest_next_steps]
    R -->|"draft or change a reply"| C[draft_reply]
    R -->|"save a note or draft"| D[save_note]
    R -->|out of scope| O[off_topic]
    R -->|unclear| Q[ambiguous_question]
    D -->|"user changed the subject"| R
    R -.->|"confirmation pending"| D
```

## Actions

| Subagent             | Action                | Target                                   | Inputs                            | Outputs                                 |
| -------------------- | --------------------- | ---------------------------------------- | --------------------------------- | --------------------------------------- |
| all four             | `read_case`           | `apex://SR_CaseContext`                  | `caseRef`                         | `caseLabel`, `context`, `publicContext` |
| `suggest_next_steps` | `find_related_cases`  | `apex://SR_RelatedCases`                 | `caseRef`                         | `relatedCases`                          |
| `suggest_next_steps` | `generate_next_steps` | `generatePromptResponse://SR_NextSteps`  | `caseContext`, `relatedCases`     | `promptResponse`                        |
| `draft_reply`        | `generate_reply`      | `generatePromptResponse://SR_ReplyDraft` | `publicContext`, `guidance`       | `promptResponse`                        |
| `save_note`          | `save_note`           | `apex://SR_SaveNote`                     | `caseRef`, `noteType`, `noteText` | `commentId`                             |

The Apex actions also return `isSuccess` and `errorMessage`. The script runs every
action except `save_note` itself; the model only picks the case and the text.

## Variables

- `case_ref`: the case number or Id. Cleared after each reply, unless a save is
  waiting for an answer.
- `case_label`, `case_context`, `public_context`, `related_cases`,
  `next_steps_text`, `reply_text`: fetched or generated. Cleared after each reply.
- `reply_guidance`: what the rep wants in the reply. A change to a draft carries
  the earlier draft here.
- `note_text`, `note_type`: the exact text waiting to be saved.
- `confirm_step`: controls saving, as below.
- `fetch_error`: why the last read failed.

## Gating Logic

`confirm_step` follows [Design patterns](../../docs/DESIGN-PATTERNS.md), with one
extra value:

- `revised`: the case or text was set or changed in this reply. It cannot be
  confirmed until the user has seen it, so confirming is not available.
- `save_note`: the user has been asked. Only now can the model call
  `confirm_request`, and only if a case and a text are both set.
- `confirmed`: `tool_save_note` becomes available. It takes the case and text from
  variables, so the model cannot reword what was confirmed.
- An unclear answer shows the text again. If the model answers without choosing
  an action, the note is dropped, so a later message cannot count as a yes.

## Data

Case, CaseComment, EmailMessage, Task, Contact and Account. All standard, all in
user mode. If comments, emails or tasks cannot be read, the context says so
instead of leaving them out.
