# Warranty_Registration: agent spec

## Purpose

Let a verified customer register a product, check the warranty of their own
products, and open a warranty claim. A person decides on every claim.

- `developer_name`: `Warranty_Registration`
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
    R2 --> PR[product_registration]
    R2 --> WC[warranty_cover]
    R2 --> CL[warranty_claim]
    R2 --> OT[off_topic]
    R2 --> P([Person])
    WC --> PR
    WC --> CL
    CL --> PR
    R -->|answer pending| PR
    R -->|answer pending| CL
```

## Subagents and actions

| Subagent                           | Action                                     | Runs             | Target                                                                 |
| ---------------------------------- | ------------------------------------------ | ---------------- | ---------------------------------------------------------------------- |
| `verification_gate`                | `lookup_contact`, `send_otp`, `verify_otp` | Model and script | `Lookup_Contact_By_Email`, `Send_Verification_OTP`, `Verify_OTP` flows |
| `product_registration`             | `get_today`                                | Script           | `WP_GetToday`                                                          |
| `product_registration`             | `check_registration`                       | Model            | `WP_CheckRegistration`. Saves nothing.                                 |
| `product_registration`             | `register_product`                         | Script           | `WP_RegisterProduct`, only when `confirm_step` is `confirmed`          |
| `warranty_cover`, `warranty_claim` | `get_my_products`                          | Script           | `WP_GetMyProducts`                                                     |
| `warranty_claim`                   | `check_claim`, `change_problem`            | Model            | `WP_CheckClaim`. Saves nothing.                                        |
| `warranty_claim`                   | `open_claim`                               | Script           | `WP_OpenClaim`, only when `confirm_step` is `confirmed`                |
| All but the gate                   | `escalate_to_human`                        | Model            | `@utils.escalate`; hidden while an answer is pending                   |

The model fills in only what the customer said. The contact Id always comes from
the verified session. The model has no saving action.

## Confirmation

`confirm_step` follows the
[library pattern](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes). The
script runs the save.

| Value                                    | Meaning                                                      |
| ---------------------------------------- | ------------------------------------------------------------ |
| blank                                    | Nothing proposed                                             |
| `proposed`                               | Details were checked in this reply, or must be shown again   |
| `product_registration`, `warranty_claim` | Checked details were shown and the customer was asked        |
| `confirmed`                              | The customer agreed; the script saves once and sets `done`   |
| `cancelled`                              | The customer declined                                        |
| `changed`                                | The customer asked for something else; the router takes over |

The question lasts for one answer. If the model replies without choosing an
action, the stored values are cleared, so a later message can never count as the
yes. An unclear answer ("maybe") shows the details again.

## Warranty rules

All in `WP_WarrantyTerms`. The model never calculates a date.

1. Take the terms whose purchase dates include the product's purchase date.
2. Use the term with the product's code. If there is none, use the one with its
   family.
3. None, or more than one: cover can't be confirmed.
4. The last covered day is the purchase date plus the months of cover.

| Cover              | Answer                                              | Claim                       |
| ------------------ | --------------------------------------------------- | --------------------------- |
| Covered            | End date, what is and isn't included                | Can be opened after a yes   |
| Ended              | Not covered, and when it ended                      | Not opened; offers a person |
| Can't be confirmed | Says so: no clear terms, or no usable purchase date | Not opened; offers a person |

## Safety rules

- **Own records only.** Every query for products and claims filters on the
  verified contact. "Not found" and "not yours" give the same message.
- **Someone else's serial number.** The customer gets a neutral message. The Apex
  result does not tell the model the reason either, so it can't let it slip.
- **Checked twice.** The save actions repeat every check, and refuse if the
  result differs from the text the customer agreed to.
- **No duplicates.** A unique field stops a second registration, and the product
  is locked while a claim is opened.
- **No promises.** The case says that no repair, replacement or refund has been
  promised.
- **Failure is safe.** On any error, nothing is saved and the customer gets a
  neutral message.

## Data

| Object                  | Used for                                                                                  |
| ----------------------- | ----------------------------------------------------------------------------------------- |
| `Asset`                 | Create and read. Contact, account, product, serial number and key, purchase date, status. |
| `Product2`              | Read active products: name, code and family.                                              |
| `Case`                  | Create and read. Linked to the asset and contact, with `WP_Warranty_Claim__c` ticked.     |
| `Contact`               | Identity check, name and account.                                                         |
| `WP_Warranty_Term__mdt` | Read. The warranty terms.                                                                 |
