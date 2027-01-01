# Case_Resolution_Agent

> A customer-facing
> Agentforce **Service** agent that enforces an email-OTP identity-verification
> gate before any service assistance, then resolves support enquiries
> (case status, human escalation).

## Purpose

An end-to-end customer service agent (Agent Script) that makes **identity
verification a mandatory first step of every session**. A `verification_gate`
subagent looks up the customer's Contact by email, sends a 6-digit one-time
code by email, and verifies the code. Only after `is_verified` is `True` does
the agent transition to a `customer_service` subagent that can explain the status
of the customer's own case or escalate the customer to a human agent.

It is the library's reference for the **verification-gate architecture pattern**
(gated transitions via `available when` + `after_reasoning` transition) combined
with Invocable Apex, Flow-backed actions, and the built-in `@utils.escalate`.

### What it can do

- Confirms the customer with an emailed code.
- Explains the status of the customer's own cases.
- Hands over to a person.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                  | The agent answers                                                  | Saved in Salesforce      |
| -------------------------------------------------------- | ------------------------------------------------------------------ | ------------------------ |
| Hi, I need help with my account                          | What is the email address on your account?                         | Nothing                  |
| sam@example.com                                          | I've sent a 6-digit code to your email. Please enter it here.      | The code, on the contact |
| _(after the code)_ What is happening with case 00001234? | The status of that case and the updates published to the customer. | Nothing                  |
| What about case 00009999? _(someone else's case)_        | I couldn't find that case on your account.                         | Nothing                  |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Folder                                        | Component(s)                                                                                           | Purpose                                                                                                                  |
| --------------------------------------------- | ------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------ |
| `aiAuthoringBundles/Case_Resolution_Agent`    | Agent Script source (`.agent`) + `bundle-meta.xml`                                                     | Agent definition (`developer_name: Case_Resolution_Agent`, `agent_type: AgentforceServiceAgent`) with the two subagents. |
| `classes/OtpGenerator` (+ `…Test`)            | Invocable Apex + test                                                                                  | Invoked by the `Send_Verification_OTP` flow to produce a random 6-digit code.                                            |
| `classes/CR_CaseLookup` (+ test)              | Invocable Apex                                                                                         | `get_case` action. Returns status and published comments, only for cases owned by the verified Contact.                  |
| `flows/Lookup_Contact_By_Email`               | Autolaunched Flow                                                                                      | `lookup_contact` action (`flow://…`). Finds a Contact by email; returns `ContactId`, `ContactName`, `Found`, `IsLocked`. |
| `flows/Send_Verification_OTP`                 | Autolaunched Flow                                                                                      | `send_otp` action. Generates + stores the code and emails it to the Contact.                                             |
| `flows/Verify_OTP`                            | Autolaunched Flow                                                                                      | `verify_otp` action. Validates the entered code against the stored code, expiry, lockout, and attempt count.             |
| `objects/Contact/fields`                      | `Verification_Code__c`, `Verification_Expiry__c`, `Verification_Attempts__c`, `Verification_Locked__c` | OTP state fields the three flows read/write.                                                                             |
| `permissionsets/Case_Resolution_Agent_Access` | Permission set                                                                                         | Grants the agent user Apex class access, FLS on the four custom fields, Contact/Case object access, and `RunFlow`.       |

Built-in action `escalate_to_human` uses `@utils.escalate` and needs no backing component.

## External Dependencies

- **Agent user** — an active user with the **Einstein Agent** license set as
  `access.default_agent_user` (ships with the placeholder
  `__AGENT_USER_PLACEHOLDER__`). Required for an `AgentforceServiceAgent`.
- **Messaging channel** — a Messaging (e.g. Messaging for In-App/Web) channel
  wired to the published bot for runtime sessions; the agent reads
  `@MessagingSession` / `@MessagingEndUser` linked variables at runtime.
- **OTP email deliverability** — the `Send_Verification_OTP` flow sends the
  code by email. The org must have email deliverability enabled (All email)
  and the target Contact must have a valid, reachable `Email`.
- **Einstein / Agentforce licenses** enabled in the org.
- **Verified sender** — the code email is sent by the org's **Default Workflow
  User** (Setup → Process Automation Settings). That user must have a verified
  email address, or no code is sent and the agent says so.
- **Contact access** — the agent user must be able to see and edit the Contact.
  A Contact with no Account is visible only to its owner by default. Triggers on
  Contact also run as the agent user, so they must work with its access.

## Deploy

```bash
sf project deploy start -d agents/Case_Resolution_Agent --target-org <your-org-alias>
sf agent publish authoring-bundle --api-name Case_Resolution_Agent --target-org <your-org-alias>
sf agent activate --api-name Case_Resolution_Agent --target-org <your-org-alias>
```

Deploy only to a non-production sandbox, scratch, or dev org.

## Post-Deploy Configuration

1. **Set the agent user** — replace `__AGENT_USER_PLACEHOLDER__` in
   `aiAuthoringBundles/Case_Resolution_Agent/Case_Resolution_Agent.agent`
   (`access.default_agent_user`) with a real active user that holds the
   **Einstein Agent** license, then re-publish.
2. **Assign the permission set** —
   `sf org assign permset -n Case_Resolution_Agent_Access` to the agent user so it
   can run the flows, invoke the Apex, and read/write the custom fields.
3. **Wire the Messaging channel** to the published bot and **activate** the
   agent (`sf agent activate --api-name Case_Resolution_Agent`).
4. **Enable email deliverability** so `Send_Verification_OTP` can send codes.

## Security notes

- Asking for a new code never clears the failed-attempt count or the lock. After
  three wrong codes the Contact stays locked until someone clears
  `Verification_Locked__c` and `Verification_Attempts__c`.
- Codes come from a cryptographically secure generator, expire after 10 minutes
  and work once.
- The code is stored on the Contact in plain text until used. Restrict field
  access to `Verification_Code__c`, or replace it with your identity provider.
- If several Contacts share an email address, the first match is used. Make
  Contact emails unique before relying on this gate.
- `Verification_Agent` and `Case_Resolution_Agent` ship identical copies of the
  three OTP flows and `OtpGenerator`, so both can be deployed to one org.

## Testing

Bundled Apex tests:

```bash
sf apex run test \
  --tests CR_CaseLookupTest \
  --tests OtpGeneratorTest \
  --target-org <alias> --wait 10
```

Manual verification (see `TEST-SCRIPT.md` for the full script):

1. `sf agent preview start --json --use-live-actions --authoring-bundle Case_Resolution_Agent --target-org <alias>`
   (or `--api-name Case_Resolution_Agent` once published + activated).
2. Say "I need help" → the agent asks for the account email (gate step 1).
3. Provide a **known** Contact's email → `lookup_contact` + `send_otp` fire and
   the agent asks for the 6-digit code.
4. Enter the code from the email → `verify_otp` sets `is_verified` and the
   agent transitions to `customer_service` and greets by name.
5. Ask about one of that Contact's cases → `get_case` returns its status. Ask about another customer's case → it says no such case was found on the account.
6. Ask for a human → `escalate_to_human` transfers the session.

A structured `AiEvaluationDefinition` test suite is a welcome contribution.

## Owner

Salesforce Agent Library maintainers
