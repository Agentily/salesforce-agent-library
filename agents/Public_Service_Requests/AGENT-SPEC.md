# Public_Service_Requests: Agent Spec

- `developer_name`: `Public_Service_Requests`
- `agent_type`: `AgentforceServiceAgent`
- Audience: residents, anonymous, through a Messaging channel

## Flow

```mermaid
flowchart TD
    start([Resident writes]) --> screen[["screen_message"]]
    screen -->|danger words| emergency[emergency]
    screen --> router[agent_router]
    router --> report[report_problem]
    router --> status[check_status]
    router --> answer[answer_question]
    router --> person[talk_to_person]
    router -->|danger in other words| emergency
    report --> check[["check_request"]]
    check -->|details missing| report
    check -->|resident says yes| open[["open_request"]]
    status --> lookup[["get_status"]]
```

## Subagents

| Subagent          | Job                                                                         |
| ----------------- | --------------------------------------------------------------------------- |
| `agent_router`    | Runs the danger check, then hands each message over. Never answers          |
| `emergency`       | Shows the approved emergency text. Asks nothing, drops any pending question |
| `report_problem`  | Collects details, shows them, and opens the case                            |
| `check_status`    | Shows the public status for a reference with its code                       |
| `answer_question` | Answers from approved answers and targets, declines the rest                |
| `talk_to_person`  | Transfers the conversation. Also handles reports about people               |

Every subagent except the router and `emergency` can also send the resident to `emergency`.

## Actions

| Action              | Target                      | Run by                                   |
| ------------------- | --------------------------- | ---------------------------------------- |
| `screen_message`    | `apex://PS_ScreenMessage`   | Script, for every message                |
| `get_request_types` | `apex://PS_GetRequestTypes` | Script                                   |
| `check_request`     | `apex://PS_CheckRequest`    | Model. Saves nothing                     |
| `resume_report`     | `apex://PS_CheckRequest`    | Model. Shows an interrupted report again |
| `open_request`      | `apex://PS_OpenRequest`     | Script, after a yes                      |
| `get_status`        | `apex://PS_GetStatus`       | Model, with reference and code           |
| `get_answers`       | `apex://PS_GetAnswers`      | Script                                   |
| `escalate_to_human` | `@utils.escalate`           | Model                                    |

## How a request is saved

`confirm_step` holds the state:

| Value                  | Meaning                                           |
| ---------------------- | ------------------------------------------------- |
| blank                  | Nothing is waiting                                |
| `proposed`             | A check ran in this reply                         |
| `report_problem`       | The full report was shown, waiting for a yes      |
| `confirmed`            | The resident agreed, and the script saves         |
| `done`, `failed`       | Saved, or refused by the final check              |
| `cancelled`, `changed` | The resident said no, or asked for something else |

`check_request` returns `ready`, `missing` or `refused`. Only `ready` leads to a question
that a yes can answer. It also returns a draft, which the script keeps and later saves.
The model never sees the draft, so it cannot change a value after the yes.

A question stays open for one reply. If the resident asks something else, the draft stays
and `resume_report` can check and show it again. That makes a new draft, which needs its
own yes. `waiting_for` names the subagent that is still
collecting details, and the router goes straight back to it.

A goodbye or a plain "no" goes to `answer_question`. In testing, the router otherwise chose
a platform action that ends the session, and repeated it many times in one reply.

## Safety rules

- **Danger first.** The configured words are checked by Apex before the model reads the
  message. The model can also send someone to `emergency` in its own judgement.
- **Two secrets for a status.** A reference is a case number and can be guessed. The
  tracking code is random and cannot. See the [README](./README.md#security).
- **Nothing about reporters.** The query for a status reads no contact details,
  description, comments or owner. A duplicate is only ever "already reported".
- **People.** `check_request` refuses a report that says who did it. The resident can
  leave that out, or talk to a person.
- **Targets, not promises.** Apex writes the sentence with the target. There is no date
  in it, and the agent adds none.
- **Apex checks everything again at save time:** type, required details, limits, and one
  case per agreement.
- **Input limits:** location 200 characters, problem 500, each detail 200. Longer text is
  refused, not cut off. Links are refused, and markup is removed.
- **Errors** shown to the resident never contain internal details.
