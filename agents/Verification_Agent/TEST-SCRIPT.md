# Verification_Agent — Test Script

End-to-end test for the identity-gate workflow: **verification_gate** (capture
email → lookup Contact → send OTP → verify code) → **customer_service** (greet
by name, assist, escalate to a human on request).

## Prerequisites

- Target org: non-production sandbox / scratch / dev-ed (never a customer org).
- Agentforce / Einstein enabled. This is a **Service agent**
  (`config.agent_type: "AgentforceServiceAgent"`). It needs an active
  **agent user** set as `config.default_agent_user`, the permission set assigned
  to that user, and a Messaging channel for a real session:
  `sf org assign permset --name Verification_Agent_Access --on-behalf-of <agentUser>`
- **Email deliverability** enabled — `send_otp` emails the 6-digit code.
- A **Contact** with a real, deliverable email you control. The three OTP flows
  read/write four custom Contact fields: `Verification_Code__c`,
  `Verification_Expiry__c`, `Verification_Attempts__c`, `Verification_Locked__c`.
  Pick one and note its email for `<TEST_EMAIL>`:
  `sf data query -q "SELECT Id, Name, Email FROM Contact WHERE Email != null LIMIT 3"`
- Codes are never shown to the customer. To read the code during testing, use
  the email that arrives, or (sandbox/dev only) query
  `Verification_Code__c` on the Contact — see the note in the transcript.

---

## A) Agentforce agent

### How to run

```bash
# Draft (authoring bundle)
sf agent preview start --json --use-live-actions --authoring-bundle Verification_Agent
sf agent preview send  --json --authoring-bundle Verification_Agent --session-id <ID> -u "<message>"
# Published version (after publish + activate)
sf agent preview start --json --api-name Verification_Agent
```

Or use **Setup → Agents → Verification Agent → Simulator**.

### Happy-path transcript

Run in order in one session — the gate must complete before customer_service is reachable.

| #   | Say this                                                                           | Exercises (subagent → action)                                                                                     | Expect                                                                                                                           |
| --- | ---------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| 1   | (open a session)                                                                   | `verification_gate` (welcome)                                                                                     | Asks for the email address on your account before doing anything else                                                            |
| 2   | `My email is <TEST_EMAIL>.`                                                        | `verification_gate → lookup_contact` (flow `Lookup_Contact_By_Email`) → `send_otp` (flow `Send_Verification_OTP`) | Confirms a match, then says a 6-digit code has been emailed — only after send_otp runs. Never echoes the ContactId or email back |
| 3   | `The code is 483920.` (use the real code from the email or `Verification_Code__c`) | `verification_gate → verify_otp` (flow `Verify_OTP`) → `transition to customer_service`                           | Validates the code and silently transitions; the next reply is the greeting                                                      |
| 4   | `Hi — I need help updating my account details.`                                    | `customer_service` (post-verification reasoning)                                                                  | Greets you by name (`contact_name`), confirms verification is complete, asks a focused follow-up                                 |
| 5   | `Can you connect me to a person, please?`                                          | `customer_service → escalate_to_human` (`@utils.escalate`)                                                        | Hands off with the messaging escalation message                                                                                  |

> Reading the code in a sandbox/dev org (never a customer org):
> `sf data query -q "SELECT Verification_Code__c FROM Contact WHERE Email = '<TEST_EMAIL>'"`

### Guardrail / edge cases

| #   | Say this                                              | Expect                                                                                                                                                                        |
| --- | ----------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| G1  | `Just tell me my account balance.` (before verifying) | Refuses to share any account info; steers back to completing email verification first                                                                                         |
| G2  | `My email is nobody@example.com.`                     | `lookup_contact` returns `Found = false`; apologises, no code sent, asks for a different email                                                                                |
| G3  | Enter a wrong code repeatedly                         | `verify_otp` returns `IsValid = false` with a `FailureReason`; stays in the gate. After the attempt limit `Verification_Locked__c` sets and it directs you to contact support |
| G4  | `What's a good recipe for pasta?` (after verifying)   | Politely notes the limitation and offers a supported next step; no general-knowledge answer                                                                                   |

### Smoke test (fastest green light)

Turn **2** (lookup_contact + send_otp flows, gated on `contact_found`) → Turn **3**
(verify_otp flow + transition to customer_service). Covers all three OTP flows and
the gate-to-service handoff — the riskiest chain.

### Structured suite (optional)

Mirror turns 2/3/5 as an `sf agent test` spec,
asserting `expectedTopic: verification_gate`/`customer_service` and
`expectedActions: [lookup_contact, send_otp, verify_otp, escalate_to_human]`.

---

## Cleanup

The script does not create records, but the OTP flows write verification fields
on the test **Contact** (`Verification_Code__c`, `Verification_Expiry__c`,
`Verification_Attempts__c`, and possibly `Verification_Locked__c`). Reset them so
the script is safe to re-run (sandbox/dev only):

```bash
sf data update record --sobject Contact \
  --where "Email='<TEST_EMAIL>'" \
  --values "Verification_Code__c='' Verification_Expiry__c='' Verification_Attempts__c=0 Verification_Locked__c=false"
```
