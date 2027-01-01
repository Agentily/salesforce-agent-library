# Agent Spec: IT_Help_Desk

## Purpose and scope

Helps employees with common IT problems, tickets and access requests. It does not
use general IT knowledge, grant access, handle passwords or show other people's
tickets.

- **Type:** `AgentforceEmployeeAgent`. It runs as the signed-in user.
- **Data:** creates cases, and reads cases that the user created and that have an
  IT ticket type.

## Subagents

```mermaid
graph TD
    R[agent_router] --> T[troubleshoot]
    R --> S[security_incident]
    R --> L[log_ticket]
    R --> A[request_access]
    R --> M[ticket_status]
    R --> G[general_help]
    T --> S
    L --> S
    L --> C[confirm_ticket]
    A --> C
    S --> C
    C -->|changes the subject| R
```

| Subagent            | What it does                                        | Actions                              |
| ------------------- | --------------------------------------------------- | ------------------------------------ |
| `troubleshoot`      | Picks an approved answer and gives one step         | `get_help_desk_info`, `get_step`     |
| `security_incident` | No troubleshooting. Prepares an urgent ticket       | `get_help_desk_info`, `check_ticket` |
| `log_ticket`        | Collects the problem, what was tried and the effect | `check_ticket`                       |
| `request_access`    | Collects the system, reason and date                | `get_help_desk_info`, `check_ticket` |
| `confirm_ticket`    | Shows the ticket, asks, and logs it after a yes     | `check_ticket`, `log_ticket`         |
| `ticket_status`     | Shows the employee's own tickets                    | `get_my_tickets`                     |
| `general_help`      | Greetings, unclear messages, contact, off-topic     | `get_help_desk_info`                 |

All three kinds of ticket share `confirm_ticket`, so there is one place that asks
and one place that saves.

## Troubleshooting

- The model sees the topics and picks one. The **script** then fetches a single
  step, so the model never has the later steps and cannot give several at once.
- After "it did not help", the script fetches the next one. When there are none
  left, or the topic does not exist, the agent offers a ticket.
- Answers are read with SOQL. `getAll()` would cut long steps to 255 characters.

## How a ticket is logged

`confirm_step` controls the process:

| Value                    | Meaning                                            |
| ------------------------ | -------------------------------------------------- |
| blank                    | Collecting details                                 |
| `proposed`               | The ticket was just checked; the employee is asked |
| `confirm_ticket`         | Waiting for the employee's answer                  |
| `confirmed`              | The employee agreed; the script logs the ticket    |
| `done`                   | The ticket was processed                           |
| `cancelled` or `changed` | The employee declined, or changed the subject      |

- The model calls only `check_ticket`, which saves nothing. After a yes, the
  script runs `log_ticket` with the checked values, so what is logged is what was
  shown.
- A change is checked and confirmed again. An unclear answer shows the ticket
  again.
- If the model answers without choosing an action, the ticket is dropped, so a
  later message cannot count as a yes.

## Actions

| Action               | Target                   | Inputs                                                           | Main outputs                                      |
| -------------------- | ------------------------ | ---------------------------------------------------------------- | ------------------------------------------------- |
| `get_help_desk_info` | `apex://IT_HelpDeskInfo` | `separator`                                                      | `today`, `topics`, `itContact`, `securityContact` |
| `get_step`           | `apex://IT_GetStep`      | `answerName`, `stepNumber`                                       | `stepText`, `nextStepNumber`                      |
| `check_ticket`       | `apex://IT_CheckTicket`  | `ticketType`, `summary`, `tried`, `impact`, `reason`, `neededBy` | checked values, `proposal`                        |
| `log_ticket`         | `apex://IT_LogTicket`    | the same                                                         | `message`, `ticketNumber`                         |
| `get_my_tickets`     | `apex://IT_MyTickets`    | `ticketNumber`                                                   | `tickets`                                         |

Every action also returns `isSuccess` and `errorMessage`. `separator` is there
because Agentforce rejects an action that has no input.

## Rules checked in Apex

The same checks run before confirming and again before saving:

- The ticket type is one of three, and set by the script.
- A problem needs a summary and its effect on work. An access request needs a
  system, a reason and a real date from today to 365 days ahead.
- Text that looks like a password, code or key is removed, and the employee is
  told. Text that is nothing else is refused.
- Each detail is kept on one line, so nobody can add a line such as "Approved".
- The same ticket is not logged twice.

## Privacy

- No action has an input for a person. Status always means the running user.
- `IT_OwnTickets` runs **without sharing**, because an employee normally loses
  access to a ticket once an IT queue owns it. Each query filters on
  `CreatedById` and on the IT ticket type instead.
- A ticket of someone else gets the same answer as one that does not exist.

## Limits

- A ticket that IT creates on someone's behalf belongs to its creator, so the
  employee does not see it here.
- Troubleshooting is as good as your approved answers.
