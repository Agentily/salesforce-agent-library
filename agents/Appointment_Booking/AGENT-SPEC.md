# Appointment_Booking: Agent Spec

- `developer_name`: `Appointment_Booking`
- `agent_type`: `AgentforceServiceAgent`
- Audience: customers, through a Messaging channel

## Flow

```mermaid
flowchart TD
    start([Customer writes]) --> gate[verification_gate]
    gate -->|email and code accepted| router[appointment_router]
    router --> view[view_appointments]
    router --> book[book_appointment]
    router --> move[move_appointment]
    router --> cancel[cancel_appointment]
    router --> help[general_help]
    book --> check[["check_change"]]
    move --> check
    cancel --> check
    check -->|customer says yes| save[["save_change"]]
    help --> person[["escalate_to_human"]]
```

## Subagents

| Subagent             | Job                                                                  |
| -------------------- | -------------------------------------------------------------------- |
| `verification_gate`  | Email code check. Nothing else is reachable before it passes         |
| `appointment_router` | Hands each request over. Never answers                               |
| `view_appointments`  | Lists the customer's upcoming appointments                           |
| `book_appointment`   | Collects type, date and time, and answers questions about free times |
| `move_appointment`   | Finds the customer's appointment, then the new time                  |
| `cancel_appointment` | Finds the customer's appointment, then cancels it                    |
| `general_help`       | Greetings, what the agent can do, handover to a person, off-topic    |

## Actions

| Action              | Target                           | Run by                          |
| ------------------- | -------------------------------- | ------------------------------- |
| `lookup_contact`    | `flow://Lookup_Contact_By_Email` | Model                           |
| `send_otp`          | `flow://Send_Verification_OTP`   | Script, or model for a new code |
| `verify_otp`        | `flow://Verify_OTP`              | Model                           |
| `list_appointments` | `apex://AB_ListAppointments`     | Script                          |
| `find_slots`        | `apex://AB_FindSlots`            | Script                          |
| `check_change`      | `apex://AB_CheckChange`          | Script                          |
| `save_change`       | `apex://AB_SaveChange`           | Script, after a yes             |
| `escalate_to_human` | `@utils.escalate`                | Model                           |

The model never calls the booking actions. It only sets the details (type, date,
time, time zone, or which appointment) and says whether the customer agreed.

## How a change is saved

`confirm_step` holds the state:

| Value                                      | Meaning                                                 |
| ------------------------------------------ | ------------------------------------------------------- |
| blank                                      | Nothing in progress                                     |
| `book`, `move`, `cancel`                   | Collecting details                                      |
| `book_ready`, `move_ready`, `cancel_ready` | The check passed, details were shown, waiting for a yes |
| `confirmed`                                | The customer agreed, and the script saves               |
| `done`, `failed`                           | Saved, or refused by the final check                    |
| `cancelled`, `changed`                     | The customer said no, or asked for something else       |

A yes counts only in a `_ready` state. Changing any detail runs the check again
and needs a new yes.

The question also closes after one reply. If the model answers without choosing an
action, the script drops the pending change, so a later message cannot count as a
yes. An unclear answer uses `ask_again`, which shows the details once more.

## Access rules

- `contact_id` is set by the verification lookup and passed by the script, never
  by the model.
- Apex returns or changes an Event only if its Name is that contact, it is on the
  configured calendar, and its Booking Status is `Booked`.
- "Not found" and "not yours" give the same message.
- Event subjects and descriptions are never read out.
