# Order_Management: agent spec

## Purpose

Let a verified customer follow their own orders and ask for a change. A person
decides on every request, and the agent never edits an order.

- `developer_name`: `Order_Management`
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
    R2 --> OS[order_status]
    R2 --> CR[change_request]
    R2 --> OT[off_topic]
    R2 --> P([Person])
    R -->|answer pending| CR
```

## Subagents and actions

| Subagent            | Action                                     | Runs             | Target                                                                 |
| ------------------- | ------------------------------------------ | ---------------- | ---------------------------------------------------------------------- |
| `verification_gate` | `lookup_contact`, `send_otp`, `verify_otp` | Model and script | `Lookup_Contact_By_Email`, `Send_Verification_OTP`, `Verify_OTP` flows |
| `order_status`      | `get_my_orders`                            | Script           | `OM_GetOrder`                                                          |
| `change_request`    | `get_order`                                | Script           | `OM_GetOrder`                                                          |
| `change_request`    | `check_change`                             | Script           | `OM_CheckChange`                                                       |
| `change_request`    | `send_request`                             | Script           | `OM_RequestChange`, only when `confirm_step` is `confirmed`            |
| All but the gate    | `escalate_to_human`                        | Model            | `@utils.escalate`; hidden while an answer is pending                   |

The model only chooses the order number, kind of change, product position,
quantity, address and reason. The script stores them, checks them, and saves
exactly the values it checked.

## Confirmation

`confirm_step` follows the
[library pattern](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes). The
script runs the save, so the model can neither save early nor change a value.

| Value            | Meaning                                                                       |
| ---------------- | ----------------------------------------------------------------------------- |
| blank            | Nothing proposed                                                              |
| `change_request` | A checked change was shown and the customer was asked                         |
| `confirmed`      | The customer agreed; the script saves once and sets `done`                    |
| `revising`       | The customer changes a detail or asks about it; it is checked and shown again |
| `cancelled`      | The customer does not want to send the request                                |
| `changed`        | The customer asked for something else; the router takes over                  |

The question lasts for one answer. If the model replies without choosing an
action, the question is closed and the stored values are cleared.

## Safety rules

- **Own orders only.** Every query filters on the verified contact Id, which
  comes from a script variable. "Not found" and "not yours" give the same message.
- **Checked twice.** `OM_RequestChange` locks the order, repeats every check, and
  compares the result with the text the customer agreed to. If the order has
  changed since, nothing is saved.
- **No second request** for the same change while one is open.
- **Your settings decide.** A status without an Order Stage record takes no
  request.
- **No promises.** A date is called an estimate, and the case says that the order
  has not been changed.
- **Failure is safe.** On any error nothing is saved, and the customer gets a
  neutral message. Long numbers that look like payment cards are removed.

## Data

| Object                | Used for                                                                                                       |
| --------------------- | -------------------------------------------------------------------------------------------------------------- |
| `Order`, `OrderItem`  | Read, and locked while a request is saved. Never changed.                                                      |
| `Case`                | Create and read. `Order_Change_Type__c`, `Order_Change_Order__c` and `Order_Change_Product__c` mark a request. |
| `CaseComment`         | Read published comments.                                                                                       |
| `Contact`             | Identity check only.                                                                                           |
| `OM_Order_Stage__mdt` | Read. One record for each order status.                                                                        |
