# Returns_Refunds: agent spec

## Purpose

Let a verified customer check whether a product can be returned, open a return
request, and follow their own returns. A person decides on every refund.

- `developer_name`: `Returns_Refunds`
- `agent_type`: `AgentforceServiceAgent`, so it needs an agent user
- Language: `en_US`, `adaptive: True`

## Flow

```mermaid
flowchart TD
    start([Every message]) --> VG[verification_gate]
    VG -->|not verified| VG
    VG -->|just verified| W[welcome]
    VG -->|verified| R[agent_router]
    W --> R2{What is it about?}
    R --> R2
    R2 --> RR[return_request]
    R2 --> RS[return_status]
    R2 --> OP[orders_and_policy]
    R2 --> OT[off_topic]
    R2 --> P([Person])
    R -->|answer pending| RR
```

## Subagents and actions

| Subagent            | Action                                     | Runs             | Target                                                                 |
| ------------------- | ------------------------------------------ | ---------------- | ---------------------------------------------------------------------- |
| `verification_gate` | `lookup_contact`, `send_otp`, `verify_otp` | Model and script | `Lookup_Contact_By_Email`, `Send_Verification_OTP`, `Verify_OTP` flows |
| `return_request`    | `get_order`                                | Script           | `RT_GetOrder`                                                          |
| `return_request`    | `check_return`                             | Script           | `RT_CheckReturn`                                                       |
| `return_request`    | `open_return`                              | Script           | `RT_OpenReturn`, only when `confirm_step` is `confirmed`               |
| `return_status`     | `get_returns`                              | Script           | `RT_MyReturns`                                                         |
| `orders_and_policy` | `get_orders`                               | Script           | `RT_MyOrders`                                                          |
| All but the gate    | `escalate_to_human`                        | Model            | `@utils.escalate`; hidden while an answer is pending                   |

The model only chooses the order number, product position, quantity and reason.
The script stores them, checks them, and saves exactly the values it checked.

## Confirmation

`confirm_step` follows the
[library pattern](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes), with
one difference: the save is run by the script, not offered to the model. So the
model can neither save early nor change a value between the proposal and the
save.

| Value            | Meaning                                                                             |
| ---------------- | ----------------------------------------------------------------------------------- |
| blank            | Nothing proposed                                                                    |
| `return_request` | A checked return was shown and the customer was asked                               |
| `confirmed`      | The customer agreed; the script saves once and sets `done`                          |
| `revising`       | The customer wants a change or asks about it; the return is checked and shown again |
| `cancelled`      | The customer declined                                                               |
| `changed`        | The customer asked for something else; the router takes over                        |

The step becomes `return_request` only if `check_return` succeeded in the same
reply. It lasts for one answer. If the model replies without choosing an action, the
question is closed and the stored values are cleared, so a later message can
never count as the yes. An unclear answer ("maybe") shows the return again.

## Safety rules

- **Own records only.** Every query filters on the verified contact Id, which
  comes from a script variable. "Not found" and "not yours" give the same
  message.
- **Checked twice.** `RT_OpenReturn` repeats every check with the order product
  locked, so two chats cannot return the same units.
- **No made-up records.** Text about an order or return is shown only if
  `record_found` or `returns_found` is true.
- **Nothing carried over.** Fetched data is cleared after each reply and hidden
  while an answer is pending.
- **No refund promises.** The case description says that no refund has been
  approved, and status results say that they don't show refunds.
- **Failure is safe.** Without a policy record, or on any error, nothing is
  opened and the customer gets a neutral message.

## Data

| Object                  | Used for                                                                              |
| ----------------------- | ------------------------------------------------------------------------------------- |
| `Order`, `OrderItem`    | Read. `BillToContactId`, `EffectiveDate`, `StatusCode`, product, family and quantity. |
| `Case`                  | Create and read. `Return_Order_Product__c` and `Return_Quantity__c` mark a return.    |
| `CaseComment`           | Read published comments.                                                              |
| `Contact`               | Identity check only.                                                                  |
| `RT_Return_Policy__mdt` | Read. The `Default` record is the policy.                                             |
