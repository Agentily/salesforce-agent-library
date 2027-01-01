# Returns_Refunds

A customer-facing Agentforce **Service** agent. It checks who the customer is
with an emailed code, says whether a product can be returned, opens a return
request after a clear yes, and shows the status of the customer's own returns.

## Purpose

"Can I send this back?" and "Where is my return?" are simple questions that take
up a lot of service time. This agent answers both from your order data and your
return policy.

It never approves, promises, calculates or pays a refund. Each return request is
a case, and a person decides on it. The agent also cannot make exceptions or
cancel a return; it offers to transfer the customer to a person instead.

### What it can do

- Confirms the customer with an emailed code.
- Checks whether a product can go back under your return policy.
- Opens a return request after a yes, and shows its status.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                                         | The agent answers                                                                               | Saved in Salesforce |
| ------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- | ------------------- |
| _(after the code)_ Return the lamp from order 00000101. Two of them are cracked | Order: 00000101<br>Product: Lamp<br>Quantity: 2<br>Reason: Cracked<br>Shall I open this return? | Nothing             |
| Yes                                                                             | Your return request is case 00001234. A person decides on any refund.                           | One case            |
| What is the status of my return?                                                | The product, the date and the status of the request.                                            | Nothing             |
| Has my refund been paid?                                                        | The status doesn't show refunds. I can transfer you to a person.                                | Nothing             |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                   | Type                | Purpose                                                                                                             |
| ------------------------------------------- | ------------------- | ------------------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Returns_Refunds`        | Agent Script        | Verification gate, router, `return_request`, `return_status`, `orders_and_policy`, a welcome and an off-topic step. |
| `customMetadata/RT_Return_Policy.Default`   | Custom metadata     | **Your return policy. Edit this first.** Type and fields are in `objects/RT_Return_Policy__mdt`.                    |
| `classes/RT_ReturnRules`                    | Apex                | The rules, used by every action below, so an item is always judged the same way.                                    |
| `classes/RT_MyOrders`                       | Invocable Apex      | Lists the customer's 5 most recent orders and the policy. Read-only.                                                |
| `classes/RT_GetOrder`                       | Invocable Apex      | Shows one order and which products can still be returned. Read-only.                                                |
| `classes/RT_CheckReturn`                    | Invocable Apex      | Checks one proposed return and words the proposal. Read-only.                                                       |
| `classes/RT_OpenReturn`                     | Invocable Apex      | The only write to returns. Checks every rule again, then creates the case.                                          |
| `classes/RT_MyReturns`                      | Invocable Apex      | Shows the customer's returns, with published comments only. Read-only.                                              |
| `classes/RT_ReturnsTest`                    | Apex test           | 13 tests, including another customer's records and failure cases.                                                   |
| `objects/Case/fields`                       | Custom fields       | `Return_Order_Product__c` and `Return_Quantity__c` link a case to what is being returned.                           |
| `flows/`, `OtpGenerator`, `objects/Contact` | Flows, Apex, fields | The identity check. The same files as in `Case_Resolution_Agent` and `Verification_Agent`.                          |
| `permissionsets/Returns_Refunds_Access`     | Permission set      | For the agent user: the Apex classes, the flows, and the contact verification fields. No access to orders or cases. |

### Why orders and cases

Orders, order products and cases are standard and work in a free Developer
Edition org. Salesforce also has a Return Order object, but it depends on extra
products, so we did not build on it. A case also gives your team a queue,
comments and assignment rules without further setup.

## External Dependencies

- **Agentforce** turned on, with an **agent user**.
- **Orders** turned on (**Setup → Order Settings**). Each order needs its **Bill
  To Contact** filled in: that is how the agent knows whose order it is.
- **Email** set up so that the code reaches the customer. See
  [Design patterns](../../docs/DESIGN-PATTERNS.md#email).

## Deploy

1. In the `.agent` file, replace `__AGENT_USER_PLACEHOLDER__` with your agent
   user's username.
2. Deploy to a sandbox or Developer Edition org first:

   ```bash
   sf project deploy start -d agents/Returns_Refunds --target-org <your-org-alias>
   ```

If you already use another agent with the same identity check, the shared files
are identical, so either one can be deployed first.

## Post-Deploy Configuration

1. **Return policy**: in **Setup → Custom Metadata Types → Return Policy →
   Manage Records**, edit **Default**. The packaged values are examples.

   | Field                     | Example                  | Meaning                                                               |
   | ------------------------- | ------------------------ | --------------------------------------------------------------------- |
   | Return Window (Days)      | 30                       | Days after the order start date. The last day still counts.           |
   | Excluded Product Families | `Gift Card;Final Sale`   | Values of the product's **Product Family** that can't be returned.    |
   | Customer Note             | Unused, original packing | Extra text the agent may tell customers. The agent does not check it. |

   If the record is missing, the agent refuses to open returns rather than guess.

2. **Permission set**: assign `Returns_Refunds_Access` to the agent user only.
3. **Who gets the return**: the agent runs your active **case assignment rule**.
   Add an entry for cases where **Return Quantity** is greater than 0. Without a
   matching rule, the case goes to your default case owner or the agent user.
4. **Your team's view**: give service staff access to the two `Return …` case
   fields and add them to the page layout. The same details are in the case
   description.
5. **Transfer to a person**: set up a messaging channel and an escalation flow.
   Without them, the agent cannot transfer anyone.
6. **Publish and activate**:

   ```bash
   sf agent publish authoring-bundle --api-name Returns_Refunds --target-org <your-org-alias>
   sf agent activate --api-name Returns_Refunds --target-org <your-org-alias>
   ```

### Limits

- The window starts on the **order start date**, because standard orders have no
  delivery date. To use another date, change `windowStart()` in
  `RT_ReturnRules`.
- Only the bill-to contact can see an order. Colleagues at the same account
  cannot.
- Every return request counts against the quantity ordered, even after its case
  is closed. If you reject one and want to let the customer ask again, clear
  **Return Quantity** on that case. It then no longer shows as a return.
- One product per request, in whole units.
- The customer gets the return number in the chat. The agent sends no
  confirmation email.
- Published case comments are shown to the customer as written.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md). To run the Apex tests:

```bash
sf apex run test --tests RT_ReturnsTest --tests OtpGeneratorTest --wait 10 --result-format human --target-org <your-org-alias>
```

Opening a return needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
