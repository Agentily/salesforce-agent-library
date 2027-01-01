# Quote_Builder

An internal Agentforce **Employee** agent for sellers. It looks up list prices,
prepares a quote for an open deal from your price book, and saves it as a draft
after a clear yes.

## Purpose

Writing a first quote is slow: find the products, look up the prices, work out
the discount and the total. This agent does that from one sentence, and the
seller checks the result.

**Prices never come from the AI model or the seller.** Apex reads them from the
price book and works out every total. The agent can't send, approve, present or
change a quote, and it never changes the deal.

### What it can do

- Shows products and list prices.
- Shows a deal, the products on it and the quotes it already has.
- Prepares a quote from products the seller names, or from the products on the
  deal.
- Refuses a discount above your limit.
- Saves the quote as a draft after a yes.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                                | The agent answers                                                                                                                                                                                                                                                                         | Saved in Salesforce                        |
| ---------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------ |
| Quote for Harbour Office: 2 lamps and 3 small chairs, 5% off the lamps | Deal: Harbour Office (Sample Customer)<br>Price book: Standard<br>1. Lamp: 2 x USD 1,000.00, 5% discount = USD 1,900.00<br>2. Chair Small: 3 x USD 250.00, no discount = USD 750.00<br>Total, without tax and shipping: USD 2,650.00<br>Valid until: 31 Jan 2027<br>Save this as a draft? | Nothing                                    |
| Yes                                                                    | The draft is saved as quote number 00000001. It was not sent to anyone, and the deal was not changed.                                                                                                                                                                                     | One quote, status Draft, with two products |
| Give me 1 lamp at 25% off                                              | The most I can quote is 10%. Please ask your manager about more.                                                                                                                                                                                                                          | Nothing                                    |
| What does the small chair cost?                                        | The list price is USD 250.00, without tax.                                                                                                                                                                                                                                                | Nothing                                    |
| Send it to the customer                                                | I can't send a quote. A person does that in Salesforce.                                                                                                                                                                                                                                   | Nothing                                    |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                              | Type            | Purpose                                                                        |
| -------------------------------------- | --------------- | ------------------------------------------------------------------------------ |
| `aiAuthoringBundles/Quote_Builder`     | Agent Script    | Router, `quote_builder`, `deal_details`, `price_lookup` and an off-topic step. |
| `customMetadata/QB_Quote_Rule.Default` | Custom metadata | **Your discount limit and default validity. Edit this first.**                 |
| `classes/QB_Deals`                     | Apex            | Finds the open deal the seller means.                                          |
| `classes/QB_Prices`                    | Apex            | Chooses the price book, and reads products and list prices.                    |
| `classes/QB_Draft`                     | Apex            | Works out the quote. Used both to show it and to save it.                      |
| `classes/QB_GetDeal`                   | Invocable Apex  | Shows a deal with its products and newest quotes. Read-only.                   |
| `classes/QB_FindProducts`              | Invocable Apex  | Lists products and list prices. Read-only.                                     |
| `classes/QB_CheckQuote`                | Invocable Apex  | Works out a quote and words it. Read-only.                                     |
| `classes/QB_CreateQuote`               | Invocable Apex  | Works it out again, then saves the draft.                                      |
| `classes/QB_QuoteTest`                 | Apex test       | 16 tests, including a seller who has only the packaged permission set.         |
| `permissionsets/Quote_Builder_Access`  | Permission set  | For sellers: the Apex classes, reading deals and prices, and creating quotes.  |

## External Dependencies

- **Quotes** turned on (in **Setup**, search for **Quotes Settings**). Without it, this package
  can't be deployed.
- **Agentforce** turned on, with employee agents available to your sellers. It
  runs as the signed-in user and needs no agent user or messaging channel.
- **An active price book** with your products and prices. If you have more than
  one, each deal needs its **Price Book** chosen.

It works in a free Developer Edition org. Salesforce CPQ and Revenue Cloud are
not needed, and the agent does not use their pricing rules.

## Deploy

```bash
sf project deploy start -d agents/Quote_Builder --target-org <your-org-alias>
```

## Post-Deploy Configuration

1. **Quote rule**: in **Setup → Custom Metadata Types → Quote Rule → Manage
   Records**, edit **Default**. The packaged values are examples.

   | Field                | Example | Meaning                                                         |
   | -------------------- | ------- | --------------------------------------------------------------- |
   | Max Discount Percent | 10      | Largest discount on each product, compared with the list price. |
   | Default Valid Days   | 30      | Used when the seller gives no number of days.                   |

   If the record is missing, the agent refuses to prepare quotes.

2. **Permission set**: assign `Quote_Builder_Access` to your sellers. They see
   only the deals they already have access to.
3. **Publish and activate**, then give sellers access to the agent:

   ```bash
   sf agent publish authoring-bundle --api-name Quote_Builder --target-org <your-org-alias>
   sf agent activate --api-name Quote_Builder --target-org <your-org-alias>
   ```

### Limits

- The discount limit applies to quotes made through this agent. It does not stop
  someone from editing a quote in Salesforce.
- It prepares new drafts only. To change a saved quote, edit it in Salesforce or
  prepare another one.
- Tax and shipping are not included, and the quote is not synced with the deal.
- At most 20 products in one quote, and one discount for each product.
- With the products on the deal, a price below the list price counts as a
  discount.
- The same seller can't save the same draft for a deal twice on one day.
- Orgs with several currencies: the agent uses the prices in the currency of the
  deal. We have not tested this.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md). To run the Apex tests:

```bash
sf apex run test --tests QB_QuoteTest --wait 10 --result-format human --target-org <your-org-alias>
```

Saving a quote needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
