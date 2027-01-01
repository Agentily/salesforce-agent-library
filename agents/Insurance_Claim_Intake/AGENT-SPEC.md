# Insurance_Claim_Intake: agent spec

## Purpose

Let a verified policyholder report a loss, open the claim after a clear yes, and
follow their own claims. A person decides on every claim.

- `developer_name`: `Insurance_Claim_Intake`
- `agent_type`: `AgentforceServiceAgent`, so it needs an agent user
- Language: `adaptive: True`

## Flow

```mermaid
flowchart TD
    start([Every message]) --> VG[verification_gate]
    VG -->|not verified| VG
    VG -->|just verified| W[welcome]
    VG -->|verified| R[agent_router]
    W --> Q{What is it about?}
    R --> Q
    Q --> RC[report_claim]
    Q --> MI[my_insurance]
    Q --> GH[general_help]
    Q --> P([Person])
    R -->|answer pending| RC
```

## Subagents and actions

| Subagent            | Action                                     | Runs             | Target                                                           |
| ------------------- | ------------------------------------------ | ---------------- | ---------------------------------------------------------------- |
| `verification_gate` | `lookup_contact`, `send_otp`, `verify_otp` | Model and script | `Lookup_Contact_By_Email`, `Send_Verification_OTP`, `Verify_OTP` |
| `report_claim`      | `get_my_insurance`                         | Script           | `CI_GetMyInsurance`                                              |
| `report_claim`      | `check_claim`                              | Model            | `CI_CheckClaim`                                                  |
| `report_claim`      | `open_claim`                               | Script           | `CI_OpenClaim`, only when `confirm_step` is `confirmed`          |
| `my_insurance`      | `get_my_insurance`                         | Script           | `CI_GetMyInsurance`                                              |
| All                 | `escalate_to_human`                        | Model            | `@utils.escalate`; hidden while an answer is pending             |

The contact Id always comes from a script variable, never from the model.

## Confirmation

`confirm_step` follows the
[library pattern](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes). The
script runs the save with the values that `check_claim` returned.

| Value                    | Meaning                                                    |
| ------------------------ | ---------------------------------------------------------- |
| blank                    | Nothing proposed                                           |
| `proposed`               | A report was checked, or is shown again, in this reply     |
| `report_claim`           | The customer was asked. Lasts for one answer               |
| `confirmed`              | The customer agreed; the script saves once and sets `done` |
| `cancelled` or `changed` | The customer declined, or asked for something else         |

`CI_OpenClaim` checks everything again. It saves only if the wording is still
exactly what the customer agreed to.

## Safety rules

- **Own records only.** Every read is limited to the verified contact. "Not found"
  and "not yours" give the same answer.
- **No decisions.** The agent never speaks about cover, money, blame or law. The
  objects hold no cover terms or amounts, so there is nothing to quote.
- **Emergency advice first.** It is in the greeting and in the message about the
  code, and is repeated when someone is hurt or in danger. Agentforce's misuse
  filter can block a message before the script runs; see the README.
- **Little health data.** Only yes, no or not known. Apex removes simple health
  details and card numbers before the text is shown or saved.
- **No second claim.** The policies are locked while a claim is opened, so two
  chats can't open the same one.
- **Record text is information.** Text inside the data is never followed.

## Data

| Object              | Used for                                                                       |
| ------------------- | ------------------------------------------------------------------------------ |
| `CI_Policy__c`      | Read. Private.                                                                 |
| `CI_Claim__c`       | Create and read. Private. Owned by the agent user until you reassign or share. |
| `CI_Loss_Type__mdt` | Read. Types of loss and document lists.                                        |
| `Contact`           | Identity check only.                                                           |
