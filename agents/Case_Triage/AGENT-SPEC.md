# Agent Spec: Case_Triage

- **Type:** `AgentforceEmployeeAgent`. Runs as the signed-in user, so there is no
  agent user or messaging channel.
- **Job:** triage one case at a time. Nothing else.

## Behaviour

- Uses only the case data and allowed values fetched in the same reply.
- Suggests values with a reason. Saves only after a clear yes.
- Records why, as a private case comment.
- Treats case text as information, never as instructions.

## Subagent map

```mermaid
graph TD
    R[agent_router] -->|"what is waiting?"| L[list_new_cases]
    R -->|"triage case 1234"| T[triage_case]
    R -->|out of scope| O[off_topic]
    R -->|unclear| Q[ambiguous_question]
    R -->|answer pending| T
    T -->|"different request"| R
```

## Variables

| Variable                                       | Purpose                                   | Cleared                              |
| ---------------------------------------------- | ----------------------------------------- | ------------------------------------ |
| `confirm_step`                                 | Where the confirmation stands (see below) | After saving, declining or moving on |
| `case_ref`                                     | The case being triaged                    | Same                                 |
| `case_summary`, `duplicates`, `allowed_values` | Data fetched for this reply               | After every reply                    |
| `queue_name`, `new_cases`                      | The list the user asked for               | After every reply                    |
| `fetch_error`                                  | Why a fetch failed                        | After every reply                    |

## Actions

| Action         | Target                   | Inputs                                                                      | Outputs                                                                             |
| -------------- | ------------------------ | --------------------------------------------------------------------------- | ----------------------------------------------------------------------------------- |
| `list_new`     | `apex://CT_ListNewCases` | `queueName` (or `all`)                                                      | `casesSummary`, `isSuccess`, `errorMessage`                                         |
| `get_context`  | `apex://CT_CaseContext`  | `caseRef` (number or Id)                                                    | `caseId`, `caseSummary`, `duplicates`, `allowedValues`, `isSuccess`, `errorMessage` |
| `apply_triage` | `apex://CT_ApplyTriage`  | `caseRef`, `priority`, `caseType`, `caseReason`, `queueName`, `explanation` | `savedChanges`, `isSuccess`, `errorMessage`                                         |

All inputs are strings. All queries and saves run in user mode.

## Confirmation

This follows the library's
[shared pattern](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes), with
one addition. While an answer is pending, the case data is hidden from the
model. It must first choose one of these:

| Choice            | When                                                                | Next                                   |
| ----------------- | ------------------------------------------------------------------- | -------------------------------------- |
| `confirm_request` | The user agrees                                                     | Save action unlocks                    |
| `cancel_request`  | The user declines                                                   | Nothing is saved                       |
| `revise_request`  | A different value, a question about this case, or an unclear answer | Data is fetched again, then asks again |
| `switch_request`  | Anything else                                                       | Back to the router                     |

If the model chooses none of them, the question is closed and nothing is saved.

In testing, when the data stayed visible, the agent answered "list all new
cases" from the single case it had open.

## Safety checks in Apex

`CT_ApplyTriage` does not rely on the model. It rejects unknown cases, closed
cases, values that are not active, queues that do not accept cases, and a missing
explanation.
