# Agent Spec: HR_Policy_Leave

## Purpose and scope

Helps employees with two things: HR policy questions, answered from approved
content, and logging their own leave requests. It does not approve leave, show
balances, discuss other employees or give legal advice.

- **Type:** `AgentforceEmployeeAgent`. It runs as the signed-in user.
- **Data:** creates standard Tasks, and reads the user's own name and manager.

## Subagents

```mermaid
graph TD
    R[agent_router] --> P[policy_question]
    R --> L[request_leave]
    R --> M[private_matter]
    R --> O[off_topic]
    R --> Q[ambiguous_question]
    L -->|changes the subject| R
```

| Subagent                          | What it does                                                | Actions                                            |
| --------------------------------- | ----------------------------------------------------------- | -------------------------------------------------- |
| `policy_question`                 | Answers from the approved answers in the script             | None                                               |
| `request_leave`                   | Collects, checks, confirms and logs a request               | `get_leave_options`, `check_leave`, `submit_leave` |
| `private_matter`                  | Other employees, sensitive topics, balances, request status | None                                               |
| `off_topic`, `ambiguous_question` | Redirects, or asks for more detail                          | None                                               |

## How a leave request is logged

`confirm_step` controls the process:

| Value                    | Meaning                                                   |
| ------------------------ | --------------------------------------------------------- |
| blank                    | Collecting the type and dates                             |
| `proposed`               | The request was just checked; the employee is being asked |
| `request_leave`          | Waiting for the employee's answer                         |
| `confirmed`              | The employee agreed; the script logs the request          |
| `done`                   | The request was processed                                 |
| `cancelled` or `changed` | The employee declined, or changed the subject             |

- The model calls only `check_leave`, which saves nothing. The checked values are
  kept in variables.
- After a yes, the **script** runs `submit_leave` with those variables. The model
  cannot call it or change the values, so what is logged is what was shown.
- `submit_leave` has no employee input. It always uses the signed-in user, so the
  agent cannot log leave for anyone else.
- If the employee changes the dates, the new request is checked and confirmed
  again. An unclear answer shows the same request again.
- If the model answers without choosing an action, the request is dropped, so a
  later message cannot count as a yes.

## Actions

| Action              | Target                   | Inputs                              | Outputs                                                                             |
| ------------------- | ------------------------ | ----------------------------------- | ----------------------------------------------------------------------------------- |
| `get_leave_options` | `apex://HR_LeaveOptions` | `separator`                         | `today`, `leaveTypes`                                                               |
| `check_leave`       | `apex://HR_CheckLeave`   | `leaveType`, `startDate`, `endDate` | `checkedType`, `checkedStart`, `checkedEnd`, `summary`, `isSuccess`, `errorMessage` |
| `submit_leave`      | `apex://HR_SubmitLeave`  | `leaveType`, `startDate`, `endDate` | `message`, `taskId`, `isSuccess`                                                    |

`separator` is there because Agentforce rejects an action that has no input.

## Rules checked in Apex

The same checks run before confirming and again before saving:

- The leave type is on the list.
- Both dates are real dates in `yyyy-MM-dd` format.
- The first day is not in the past, and at most 365 days ahead.
- The last day is not before the first day.
- The request covers at most 60 days and at least one weekday.

Weekdays are Monday to Friday. Public holidays are not deducted, and the summary
says so.

## Limits

- It does not detect overlapping or repeated requests.
- It cannot report the status of an earlier request.
