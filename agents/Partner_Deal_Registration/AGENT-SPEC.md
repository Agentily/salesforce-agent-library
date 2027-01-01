# Partner_Deal_Registration: agent spec

|        |                                                                                                                                                               |
| ------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Name   | `Partner_Deal_Registration`                                                                                                                                   |
| Type   | `AgentforceServiceAgent`                                                                                                                                      |
| Users  | Contacts of reseller and referral partners                                                                                                                    |
| Job    | Register a deal, and report the status of the partner's own registrations                                                                                     |
| Never  | Approves or declines, promises protection, a discount or a margin, creates an opportunity, or says why a deal needs review                                    |
| Writes | One `DR_Deal_Registration__c` per confirmed deal, one `DR_Deal_Check__c` per checked customer and day, a lock row, and the verification fields on the contact |

## Flow

```mermaid
flowchart TD
    start([Message]) --> gate[verification_gate]
    gate -->|not verified| code[Ask for email, send and check code]
    gate -->|verified, answer pending| register[register_deal]
    gate -->|verified| router[partner_router]
    router -->|not an active partner| help[partner_help]
    router --> register
    router --> status[deal_status]
    router --> help
    register -->|other request| router
```

The gate runs on every message. It is the one from `Case_Resolution_Agent`, apart from
where it leads.

## Subagents

| Subagent            | Data                                    | Actions the model can choose                                                                                               |
| ------------------- | --------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `verification_gate` | None until the code is correct          | `lookup_contact`, `send_otp`, `verify_otp`                                                                                 |
| `partner_router`    | `DR_GetPartner`, run by the script      | Moves to the other subagents                                                                                               |
| `register_deal`     | Only the deal being registered          | `check_deal`, `confirm_request`, `cancel_request`, `change_details`, `ask_again`, `show_again`, `switch_request`, handover |
| `deal_status`       | `DR_MyRegistrations`, run by the script | `choose_registrations`, handover                                                                                           |
| `partner_help`      | None, on purpose                        | Handover                                                                                                                   |

## How a deal is saved

1. The partner gives the customer, web domain, product, value and currency, close date
   and a description.
2. `DR_CheckDeal` tidies and checks them, refuses the partner's own duplicate, counts the
   check, and returns the exact text to confirm and the outcome.
3. The agent shows both and asks. `confirm_step` becomes `register_deal`.
4. On the next message the model must choose: agree, decline, change, ask again or
   switch. If it answers in words alone, `confirm_step` becomes `unanswered`. Then the
   deal has to be shown again before a yes counts.
5. Only after "agree" does the script, not the model, run `DR_SubmitDeal`, once, with the
   checked values and the text that was shown.
6. `DR_SubmitDeal` locks the partner and the customer and runs every check again. If the
   text would differ, or the deal is now a duplicate, it saves nothing. A conflict
   doesn't stop it: the status becomes Needs Review.

## How conflict details stay inside

1. `DR_ConflictGuard` is the only class that runs without sharing. Its methods return
   true or false. Nothing else about a match leaves it, not even in an error.
2. It writes the reason to `Channel_Review_Note__c`. The agent's permission set gives no
   access to that field, and no action reads it.
3. The script and the model therefore never hold the reason, so no question or hidden
   instruction can bring it out.
4. Needs review also covers harmless cases, such as a customer without a web domain. The
   agent says so, and answers in the same way for every company.
5. Checks are limited per partner and day, one deal at a time, and recorded for staff.
   Submitting counts too, so it is no way around the limit.
6. Unexpected errors give one general sentence. The log holds the type of error only.

## Safety rules

- The contact Id always comes from the verification step. The model can't set it.
- Every action checks again that the partner is active.
- The agent's permission set can create registrations but not edit them. It can't set a
  status, a reason or an expiry date.
- The reason for a decision is shown only once the status is Approved, Declined or
  Withdrawn, because it can be a draft until then.
- Descriptions and reasons are information, not instructions. All text is put on one
  line, so that it can't imitate other lines of the summary.
- Registrations are fetched again for each question and forgotten after each reply.
- Everything except `DR_ConflictGuard` and the settings is read and saved in user mode.
