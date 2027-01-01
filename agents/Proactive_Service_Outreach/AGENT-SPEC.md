# Proactive_Service_Outreach: agent spec

|        |                                                                                                                                        |
| ------ | -------------------------------------------------------------------------------------------------------------------------------------- |
| Name   | `Proactive_Service_Outreach`                                                                                                           |
| Type   | `AgentforceEmployeeAgent`                                                                                                              |
| Users  | Service reps. Never customers                                                                                                          |
| Job    | Explain a known issue, find customers who may be affected, and prepare approved updates for review                                     |
| Never  | Sends anything, writes or changes customer wording, promises anything, claims a list is complete, or changes an issue or a saved draft |
| Writes | One `PO_Outreach__c` per confirmed customer: a draft, or a note of why the customer was skipped                                        |

## Flow

```mermaid
flowchart TD
    start([Message]) --> router[agent_router]
    router --> issues[known_issues]
    router --> customers[find_customers]
    router --> status[outreach_status]
    router --> help[general_help]
    router --> updates[prepare_updates]
    router -->|answer pending| updates
    updates -->|other request| router
```

## Subagents

| Subagent          | Data                                                          | Actions the model can choose                                                          |
| ----------------- | ------------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| `agent_router`    | None                                                          | Moves to a subagent                                                                   |
| `known_issues`    | `PO_ListIssues`, run by the script                            | `explain_issue`, `show_page`                                                          |
| `find_customers`  | Active issue titles, run by the script                        | `find_customers` (`PO_FindCustomers`)                                                 |
| `prepare_updates` | Active issue titles, run by the script, if nothing is pending | `prepare_updates`, `confirm_request`, `cancel_request`, `ask_again`, `switch_request` |
| `outreach_status` | Active issue titles, run by the script                        | `show_status` (`PO_OutreachStatus`)                                                   |
| `general_help`    | None                                                          | None                                                                                  |

## How drafts are saved

1. The model passes on the issue and the customers the user chose.
2. Apex finds the customers, leaves out those who can't be emailed or already have
   a draft, and builds the exact text to confirm from the approved wording.
3. The agent shows that text and asks. `confirm_step` becomes `prepare_updates`.
4. On the next message the model must choose: agree, decline, change, ask again or
   switch. If it answers without choosing, the question is closed, so a later
   message can't count as the yes.
5. Only after "agree" does the script, not the model, run the save, once, with the
   stored issue, customers and text.
6. The save builds the text again. If it differs from what was shown, nothing is
   saved. A unique key for issue and contact stops a second draft.

## Safety rules

- The model never writes a customer message. Drafts hold the approved subject and
  wording, copied by Apex. The issue title and internal summary are never part of
  a saved draft.
- Changing approved wording needs a new approval: a validation rule enforces it.
- Unapproved wording is never returned to the agent.
- If email opt-out can't be read, nothing is prepared.
- Every list gives the rules, the total, the reason for each customer, and what was
  cut off, not read or not listed.
- Text from records is information, not instructions.
- Fetched data is cleared after each reply, and is not available while an answer
  is pending.
- Apex runs in user mode, so users see only what is shared with them. The
  exception is `PO_SafetyChecks`: it looks for existing drafts in system mode, so
  that a colleague's draft stops a second one. It returns only keys.
