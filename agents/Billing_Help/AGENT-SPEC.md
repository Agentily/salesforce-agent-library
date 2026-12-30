# Billing_Help: agent spec

|        |                                                                                                |
| ------ | ---------------------------------------------------------------------------------------------- |
| Name   | `Billing_Help`                                                                                 |
| Type   | `AgentforceServiceAgent`                                                                       |
| Users  | Customers                                                                                      |
| Job    | Explain the customer's own charges and balance, and open a billing dispute                     |
| Never  | Takes payments, asks for card or bank details, changes an invoice, promises a refund or credit |
| Writes | One case per confirmed dispute, and the verification fields on the contact                     |

## Flow

```mermaid
flowchart TD
    start([Message]) --> gate[verification_gate]
    gate -->|not verified| code[Ask for email, send and check code]
    gate -->|verified, answer pending| dispute[open_dispute]
    gate -->|verified| router[billing_router]
    router --> explain[explain_billing]
    router --> dispute
    router --> help[general_help]
    router --> person([Person])
    dispute -->|other request| router
```

The gate runs on every message. It is the one from `Case_Resolution_Agent`,
apart from where it leads.

## Subagents

| Subagent            | Data                                   | Actions                                                                                                   |
| ------------------- | -------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| `verification_gate` | None until the code is correct         | `lookup_contact`, `send_otp`, `verify_otp`                                                                |
| `billing_router`    | None                                   | Moves to the other subagents, or hands over to a person                                                   |
| `explain_billing`   | `BL_BillingLookup`, run by the script  | `choose_view`, handover                                                                                   |
| `open_dispute`      | `BL_PrepareDispute`, run by the script | `prepare`, `confirm_request`, `cancel_request`, `revise_request`, `ask_again`, `switch_request`, handover |
| `general_help`      | None                                   | Handover                                                                                                  |

## How a dispute is saved

1. The customer gives the invoice, the charge and the reason.
2. The script runs `BL_PrepareDispute`, which finds the invoice among the
   customer's own and writes the text to confirm.
3. The agent shows that text and asks. `confirm_step` becomes `open_dispute`.
4. On the next message the model must choose: agree, decline, change, ask again or
   switch. An unclear answer or a question shows the same dispute again. If the
   model answers without choosing, the question is closed and the dispute is
   forgotten, so a later message cannot count as the yes.
5. Only after "agree" does the script, not the model, run `BL_OpenDispute`, once,
   with the stored values and the text that was shown.
6. `BL_OpenDispute` runs every check again. If the text would now differ, or the
   invoice already has an open dispute, it saves nothing.

## Safety rules

- The contact Id always comes from the verification step. The model cannot set it.
- "Not found", "not yours" and "still a draft" give the same answer.
- Balances and differences are worked out in Apex, not by the model.
- Text on an invoice is information, not instructions. The agent leaves out
  anything in it that promises a refund.
- Fetched data is cleared after each reply, and hidden while an answer is pending.
- Apex runs in system mode so that the agent user needs no access to invoices.
  The contact filter is therefore the access control.
