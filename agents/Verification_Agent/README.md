# Verification_Agent

## Purpose

Customer service agent that verifies a customer's identity via **email OTP**
as the mandatory first step of every session. A verification-gate subagent
looks up the Contact by email, sends a 6-digit code, and validates it; only
after a successful challenge does the session transition to the full
customer-service subagent. Includes lockout handling after repeated failures.

## Components

| Folder                                     | Component(s)                   | Purpose                                                                                                                                     |
| ------------------------------------------ | ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Verification_Agent`    | Agent Script source (`.agent`) | Agent definition: verification gate + customer service subagents                                                                            |
| `classes/OtpGenerator` (+ test)            | Invocable Apex                 | Generates the 6-digit code                                                                                                                  |
| `flows/Lookup_Contact_By_Email`            | Autolaunched Flow              | Finds the Contact for the email the customer provides                                                                                       |
| `flows/Send_Verification_OTP`              | Autolaunched Flow              | Generates the 6-digit code, stamps it on the Contact, emails it                                                                             |
| `flows/Verify_OTP`                         | Autolaunched Flow              | Validates the entered code (match, expiry, lockout)                                                                                         |
| `objects/Contact/fields`                   | 4 custom fields                | `Verification_Code__c`, `Verification_Expiry__c`, `Verification_Attempts__c`, `Verification_Locked__c` — extend the standard Contact object |
| `permissionsets/Verification_Agent_Access` | Permission set                 | Contact access, the four verification fields, `OtpGenerator` and flow access                                                                |

## External Dependencies

- **Messaging channel** — the agent connects via Messaging (Enhanced); a
  channel must be configured in the target org.
- **Agentforce Service Agent licensing** enabled in the target org.
- **Email deliverability** enabled (the OTP flow sends email).
- Linked context variables assume **MessagingSession / MessagingEndUser**
  objects (Messaging for In-App and Web).
- **Verified sender** — the code email is sent by the org's **Default Workflow
  User** (Setup → Process Automation Settings). That user must have a verified
  email address, or no code is sent and the agent says so.
- **Contact access** — the agent user must be able to see and edit the Contact.
  A Contact with no Account is visible only to its owner by default. Triggers on
  Contact also run as the agent user, so they must work with its access.

## Deploy

```bash
sf project deploy start -d agents/Verification_Agent -o <your-org-alias>
sf agent publish authoring-bundle --api-name Verification_Agent -o <your-org-alias>
```

## Post-Deploy Configuration

1. Set `access.default_agent_user` in the agent script to a valid service-agent user
   for your org (replace `__AGENT_USER_PLACEHOLDER__`) before deploying.
2. Assign the `Verification_Agent_Access` permission set to the agent user so the
   flows can read/write the verification fields.
3. Wire the agent to your Messaging channel and activate it.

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

1. Open a messaging session with the agent; it must ask for your email before
   anything else.
2. Provide an email that matches a Contact → expect a 6-digit code by email.
3. Enter a wrong code repeatedly → expect failure reasons, then lockout via
   `Verification_Locked__c` after the attempt limit.
4. Enter the correct code → expect a personalised greeting from the
   customer-service subagent and normal support handling afterwards.
5. Ask for a human → expect escalation via the messaging escalation flow.

## Owner

Salesforce Agent Library maintainers
