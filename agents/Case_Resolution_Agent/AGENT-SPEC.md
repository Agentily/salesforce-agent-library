# Case_Resolution_Agent — Agent Spec

## Purpose

A customer-facing Agentforce **Service** agent. Every
session begins with a mandatory email-OTP identity check; only after a
successful challenge does the agent provide service assistance (case status and human escalation). Identity data, internal IDs, and
verification codes are never exposed to the customer.

- `developer_name`: `Case_Resolution_Agent`
- `agent_label`: `Case Resolution Agent`
- `agent_type`: `AgentforceServiceAgent` (requires `default_agent_user`)
- `default_agent_user`: `__AGENT_USER_PLACEHOLDER__` (genericized in library copy)
- Language: `en_US`, `adaptive: True`

## Architecture — Verification Gate

```mermaid
flowchart TD
    start([Session start]) --> VG[start_agent: verification_gate]
    VG -->|customer gives email| LC[["lookup_contact<br/>flow://Lookup_Contact_By_Email"]]
    LC -->|Found=True & not locked & otp_sent=False| SO[["send_otp<br/>flow://Send_Verification_OTP"]]
    SO -->|otp_sent=True, code entered| VO[["verify_otp<br/>flow://Verify_OTP"]]
    VO -->|is_verified == True| CS[subagent: customer_service]
    CS --> SC[["get_case<br/>apex://CR_CaseLookup"]]
    CS --> ESC[["escalate_to_human<br/>@utils.escalate"]]
```

Gating is enforced with `available when` guards on `send_otp`
(`contact_found == True and contact_locked == False and is_verified == False`)
and `verify_otp` (`otp_sent == True and is_verified == False`), plus an
`after_reasoning` transition `if is_verified == True: transition to
@subagent.customer_service`.

## Subagents

### `verification_gate` (start agent)

Mandatory first step. Asks for the email, looks up the Contact, sends the OTP,
verifies the code. Instructions forbid revealing IDs/codes, forbid re-running
`lookup_contact` for an already-matched email, and forbid resending the OTP
unless the customer explicitly asks. Transitions to `customer_service` only when
`is_verified` becomes `True`.

### `customer_service`

Verified session. Greets by `contact_name`, answers support enquiries, and can
explain the status of the customer's own case or escalate to a human. Honesty about tool limits;
no internal data exposure.

## Actions / targets

| Action              | Subagent          | Target                           | Backing component                                   |
| ------------------- | ----------------- | -------------------------------- | --------------------------------------------------- |
| `lookup_contact`    | verification_gate | `flow://Lookup_Contact_By_Email` | `flows/Lookup_Contact_By_Email`                     |
| `send_otp`          | verification_gate | `flow://Send_Verification_OTP`   | `flows/Send_Verification_OTP` → `OtpGenerator` Apex |
| `verify_otp`        | verification_gate | `flow://Verify_OTP`              | `flows/Verify_OTP`                                  |
| `get_case`          | customer_service  | `apex://CR_CaseLookup`           | `CR_CaseLookup`                                     |
| `escalate_to_human` | customer_service  | `@utils.escalate` (built-in)     | none                                                |

## Session variables

Internal: `contact_email`, `contact_id`, `contact_name`, `contact_found`,
`contact_locked`, `otp_sent`, `is_verified` (single source of truth for
verification, set only by a successful `verify_otp`).
External (linked): `EndUserId` (@MessagingSession.MessagingEndUserId),
`RoutableId` (@MessagingSession.Id), `ContactId` (@MessagingEndUser.ContactId).

## Backing data model

- **Contact**: `Verification_Code__c`, `Verification_Expiry__c`,
  `Verification_Attempts__c`, `Verification_Locked__c` — OTP state managed by the
  Send/Verify flows (code, expiry window, attempt count, lockout).
- **Case**: read only, filtered to the verified Contact.

## Configuration / dependencies

- Active agent user with the **Einstein Agent** license (`default_agent_user`).
- Permission set `Case_Resolution_Agent_Access` assigned to the agent user (Apex
  class access, FLS on the four custom fields, Contact/Case access, `RunFlow`).
- A Messaging channel wired to the published bot for runtime sessions.
- Email deliverability enabled for the OTP email.
