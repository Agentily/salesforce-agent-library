# Cancellation_Retention — Agent Spec

## Purpose

Verify the customer, find what they want to cancel, ask once for an optional
reason, show at most one approved offer, and log the confirmed choice.

- `developer_name`: `Cancellation_Retention`
- `agent_type`: `AgentforceServiceAgent`
- `default_agent_user`: `__AGENT_USER_PLACEHOLDER__`
- Language: `en_US`, `adaptive: True`

## Flow

```mermaid
flowchart TD
    start([Session start]) --> VG[verification_gate]
    VG -->|is_verified| R[agent_router]
    R --> C[cancellation]
    R --> Q[cancellation_question]
    R --> P[talk_to_person]
    R --> O[off_topic]
    C --> I{Item clear?}
    I -->|already open| X[Give the existing reference]
    I -->|yes| W{Reason, asked once}
    W -->|given| F{Approved offer fits?}
    W -->|declined, or repeats cancel| K[Confirm cancellation]
    F -->|no| K
    F -->|yes| S[Show offer and cancel side by side]
    S -->|cancel| K
    S -->|offer| M[Confirm offer]
    K -->|yes| L[(Case)]
    M -->|yes| L
```

## Rules

1. Nothing about the account is shown before verification.
2. The reason is optional and asked once per conversation.
3. One offer at most per conversation, only for a reason that was given, and only
   from active `CX_Offer__mdt` records.
4. Both choices need one clear yes. Repeating "cancel" counts as a yes to a
   cancellation confirmation.
5. The agent never says that something is cancelled or changed, only logged.
6. An item that is not on file never blocks a cancellation.
7. An open cancellation of the same item is not logged twice. An open request to
   cancel everything covers each item. An accepted offer never blocks cancelling.

## Subagents

| Subagent                | Role                                                                              |
| ----------------------- | --------------------------------------------------------------------------------- |
| `verification_gate`     | Start agent. Shared email-code check. Hands over only when `is_verified` is true. |
| `agent_router`          | Routes only. Goes straight back to `cancellation` while an answer is pending.     |
| `cancellation`          | Item, reason, offer, confirmation and logging.                                    |
| `cancellation_question` | Answers from approved answers only.                                               |
| `talk_to_person`        | Transfers the customer. Also for complaints and changes to an earlier request.    |
| `off_topic`             | Greetings and anything unrelated.                                                 |

## Actions

| Action                              | Target                           | Run by           | Writes   |
| ----------------------------------- | -------------------------------- | ---------------- | -------- |
| `lookup_contact`                    | `flow://Lookup_Contact_By_Email` | model            | no       |
| `send_otp`                          | `flow://Send_Verification_OTP`   | script, or model | Contact  |
| `verify_otp`                        | `flow://Verify_OTP`              | model            | Contact  |
| `find_item` (also as `choose_item`) | `apex://CX_FindItem`             | script and model | no       |
| `find_offer` (as `record_reason`)   | `apex://CX_FindOffer`            | model            | no       |
| `submit_request`                    | `apex://CX_SubmitRequest`        | script only      | one Case |
| `escalate_to_human`                 | `@utils.escalate`                | model            | no       |

The contact Id always comes from the session variable `contact_id`.

## State

- `confirm_step`: blank → `cancellation` (waiting for a yes) → `confirmed` →
  `done`. Also `cancelled` and `changed`. The script logs the request only at
  `confirmed`; the model has no save action.
- If a reply to a pending confirmation used no action, the question is closed.
  The item and reason are kept, so the customer is only asked to confirm again.
- `open_question`: `reason` or `offer` while the customer is answering one of
  those questions.
- `next_step`: `person` or `question` when the customer asks for one of those
  instead of answering. The router then goes straight there.
- `reason_asked` and `offer_shown` are kept for the whole conversation, so that
  neither is repeated. The item, reason and offer are cleared once a request is
  logged or declined.

## The Case

| Field         | Value                                                                            |
| ------------- | -------------------------------------------------------------------------------- |
| `ContactId`   | The verified contact                                                             |
| `AssetId`     | The item, if it is on file                                                       |
| `Subject`     | `Cancellation request: <item>` or `Offer accepted: <item>`                       |
| `Description` | Decision, item, reason, the customer's words, and the offer accepted or declined |

Everything else uses your org's defaults.
