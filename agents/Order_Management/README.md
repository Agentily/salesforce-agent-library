# Order_Management

A customer-facing Agentforce **Service** agent. It checks who the customer is
with an emailed code, shows their own orders and delivery details, and sends a
request to change or cancel an order after a clear yes.

## Purpose

"Where is my order?" and "Can I still change it?" are among the most common
service questions. This agent answers the first from your order data, and turns
the second into a case with everything your team needs.

**It never changes or cancels an order itself.** A person decides on every
request. It never promises a delivery date, a price or a refund.

### What it can do

- Confirms the customer with an emailed code.
- Shows the customer's orders, products, delivery date and tracking number.
- Sends a request for another address, another quantity or a cancellation, after
  a yes.
- Shows what happened to requests the customer sent earlier.

To send back something that has arrived, use
[Returns_Refunds](../Returns_Refunds/).

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                        | The agent answers                                                                                                                                                               | Saved in Salesforce           |
| ---------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------- |
| _(after the code)_ Where is my order 00000110? | Your order is confirmed. The estimated delivery date is 5 Jan 2027. The carrier is Example Post, with tracking number EX-100.                                                   | Nothing                       |
| Cancel order 00000111, I ordered it twice      | Order: 00000111<br>Request: Cancel the order<br>Reason: ordered it twice<br>A person will decide on it. Shall I send this request?                                              | Nothing                       |
| Yes                                            | Your request has been sent. The number is 00001234. The order has not been changed yet.                                                                                         | One case, linked to the order |
| I want 2 lamps instead of 3 on order 00000113  | Order: 00000113<br>Request: Change a quantity<br>Product: Lamp (number 1 in the order)<br>Quantity now: 3<br>New quantity: 2<br>Reason: Not given<br>Shall I send this request? | Nothing                       |
| Show order 00000114 _(someone else's order)_   | No order with that number was found for you.                                                                                                                                    | Nothing                       |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                   | Type                | Purpose                                                                                        |
| ------------------------------------------- | ------------------- | ---------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Order_Management`       | Agent Script        | Verification gate, router, `order_status`, `change_request`, a welcome and an off-topic step.  |
| `customMetadata/OM_Order_Stage.*`           | Custom metadata     | **What to say about each order status, and which changes can be requested. Edit these first.** |
| `classes/OM_Orders`                         | Apex                | Finds the customer's own orders and words them.                                                |
| `classes/OM_ChangeRequest`                  | Apex                | The rules for a change, used both to show it and to save it.                                   |
| `classes/OM_GetOrder`                       | Invocable Apex      | Shows one order or the newest five, with change requests. Read-only.                           |
| `classes/OM_CheckChange`                    | Invocable Apex      | Checks one change and words it for the customer. Read-only.                                    |
| `classes/OM_RequestChange`                  | Invocable Apex      | Checks everything again, then opens the case.                                                  |
| `classes/OM_OrdersTest`                     | Apex test           | 16 tests, including another customer's order and a repeated yes.                               |
| `objects/Order/fields`                      | Custom fields       | `Carrier__c`, `Tracking_Number__c` and `Expected_Delivery_Date__c`. All optional.              |
| `objects/Case/fields`                       | Custom fields       | What the customer asked to change, and on which order and product.                             |
| `flows/`, `OtpGenerator`, `objects/Contact` | Flows, Apex, fields | The identity check. The same files as in the other agents that verify customers.               |
| `permissionsets/Order_Management_Access`    | Permission set      | For the agent user. No access to orders or cases.                                              |
| `permissionsets/Order_Management_Staff`     | Permission set      | For your team: the new fields on orders and cases.                                             |

## External Dependencies

- **Agentforce** turned on, with an **agent user**.
- **Orders** turned on (**Setup → Order Settings**). Each order needs its **Bill
  To Contact** filled in: that is how the agent knows whose order it is.
- **Email** set up so that the code reaches the customer. See
  [Design patterns](../../docs/DESIGN-PATTERNS.md#email).

It works in a free Developer Edition org. Salesforce Order Management is a
separate product, and this agent does not need it.

## Deploy

1. In the `.agent` file, replace `__AGENT_USER_PLACEHOLDER__` with your agent
   user's username.
2. Deploy to a sandbox or Developer Edition org first:

   ```bash
   sf project deploy start -d agents/Order_Management --target-org <your-org-alias>
   ```

If you already use another agent with the same identity check, the shared files
are identical, so either one can be deployed first.

## Post-Deploy Configuration

1. **Order stages**: in **Setup → Custom Metadata Types → Order Stage → Manage
   Records**, add one record for each order status you use. Two examples are
   packaged, `Draft` and `Activated`. Both allow every change.

   | Field                                                           | Meaning                                             |
   | --------------------------------------------------------------- | --------------------------------------------------- |
   | Status Value                                                    | API name of the order status.                       |
   | Customer Text                                                   | What the agent tells the customer about it.         |
   | Allow Address Change, Allow Quantity Change, Allow Cancellation | Whether the customer may ask for it in this status. |

   For a status without a record, the agent shows no status, takes no request,
   and offers a person. Turn the changes off for orders that have been shipped.

2. **Delivery details**: fill in **Carrier**, **Tracking Number** and **Expected
   Delivery Date** from your shipping system, or by hand. Until then the agent
   says that they are not recorded.
3. **Permission sets**: assign `Order_Management_Access` to the agent user only,
   and `Order_Management_Staff` to the people who handle orders. Add the fields
   to your page layouts.
4. **Who gets the requests**: the agent runs your active **case assignment
   rule**. Add an entry for cases where **Order Change Type** is not blank.
   Without a matching rule, the case goes to your default case owner or the agent
   user.
5. **Transfer to a person**: set up a messaging channel and an escalation flow.
   Without them, the agent cannot transfer anyone.
6. **Publish and activate**:

   ```bash
   sf agent publish authoring-bundle --api-name Order_Management --target-org <your-org-alias>
   sf agent activate --api-name Order_Management --target-org <your-org-alias>
   ```

### Limits

- Only the bill-to contact can see an order. Colleagues at the same account
  cannot.
- One change per request. The agent can't add another product to an order.
- While a cancellation request is open, the agent takes no other request for that
  order. It also refuses a second open request for the same change.
- The agent checks that an address looks complete, not that it exists.
- A closed request does not show whether the change was made. Add a **published**
  case comment to tell the customer. It is shown as written.
- The agent sends no confirmation email.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md). To run the Apex tests:

```bash
sf apex run test --tests OM_OrdersTest --tests OtpGeneratorTest --wait 10 --result-format human --target-org <your-org-alias>
```

Sending a request needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
