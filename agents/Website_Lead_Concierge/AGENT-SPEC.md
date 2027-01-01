# Website_Lead_Concierge: Agent Spec

- `developer_name`: `Website_Lead_Concierge`
- `agent_type`: `AgentforceServiceAgent`
- Audience: anonymous website visitors, through a Messaging channel

## Flow

```mermaid
flowchart TD
    start([Visitor writes]) --> router[agent_router]
    router --> answer[answer_question]
    router --> details[contact_details]
    router -->|only after details were saved| meeting[book_meeting]
    router --> person[talk_to_person]
    details --> check[["check_details"]]
    check -->|visitor says yes| save[["save_lead"]]
    meeting --> slot[["check_meeting"]]
    slot -->|visitor says yes| book[["book_meeting"]]
```

## Subagents

| Subagent          | Job                                                                          |
| ----------------- | ---------------------------------------------------------------------------- |
| `agent_router`    | Hands each message over. Never answers                                       |
| `answer_question` | Answers from approved answers, asks one optional question, declines the rest |
| `contact_details` | Collects name, company and email, shows them with the consent wording, saves |
| `book_meeting`    | Shows free times and books one meeting                                       |
| `talk_to_person`  | Transfers the conversation                                                   |

## Actions

| Action              | Target                   | Run by               |
| ------------------- | ------------------------ | -------------------- |
| `get_answers`       | `apex://WL_GetAnswers`   | Script               |
| `get_status`        | `apex://WL_GetStatus`    | Script               |
| `check_details`     | `apex://WL_CheckDetails` | Model. Saves nothing |
| `save_lead`         | `apex://WL_SaveLead`     | Script, after a yes  |
| `find_slots`        | `apex://WL_FindSlots`    | Script               |
| `check_meeting`     | `apex://WL_CheckMeeting` | Model. Books nothing |
| `book_meeting`      | `apex://WL_BookMeeting`  | Script, after a yes  |
| `escalate_to_human` | `@utils.escalate`        | Model                |

## How something is saved

`confirm_step` holds the state:

| Value                             | Meaning                                          |
| --------------------------------- | ------------------------------------------------ |
| blank                             | Nothing is waiting                               |
| `proposed`                        | A check ran in this reply                        |
| `contact_details`, `book_meeting` | Details were shown, waiting for a yes            |
| `confirmed`                       | The visitor agreed, and the script saves         |
| `done`, `failed`                  | Saved, or refused by the final check             |
| `cancelled`, `changed`            | The visitor said no, or asked for something else |

`waiting_for` names the subagent that is still collecting details or a meeting time. The
router then goes straight back to it, without asking the model. In testing the router
sometimes answered such a reply itself and claimed that details had been passed on.

The script saves the values that were checked and shown, not new ones from the model.
A question stays open for one reply. Agreeing to pass on details never books a
meeting: that needs its own yes.

## Safety rules

- **No lookups for visitors.** `check_details` checks the format only. `save_lead`
  tests for a known email address to flag a duplicate for staff, and returns the same
  reply either way.
- **The meeting belongs to this conversation's lead.** `save_lead` returns a random
  `booking_key` to a variable that only the script sets. The meeting actions take that
  key, never a lead Id. The key is hidden from the model's view of the output.
- **Apex checks everything again at save time:** format, consent wording, limits, one
  lead per messaging session, one meeting per enquiry, and whether the time is free.
- **Input limits:** name 80 characters, company 120, email 80, need 300, size and
  timing 80 each. Links, markup and spreadsheet formulas are refused in names. Optional
  answers are shortened, never refused.
- **Errors** shown to the visitor never contain internal details.
