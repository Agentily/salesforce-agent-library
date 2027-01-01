# Warranty_Registration

A customer-facing Agentforce **Service** agent. It checks who the customer is
with an emailed code, registers products they bought, says whether their
products are under warranty, and opens warranty claims after a clear yes.

## Purpose

"I want to register my kettle", "Is it still under warranty?" and "It stopped
working" are simple requests that take up a lot of service time. This agent
handles all three from your product catalogue and your own warranty terms.

It never promises a repair, a replacement or a refund. Each claim is a case, and
a person decides on it. If a product is out of cover, or its cover can't be
confirmed, the agent says so and offers to transfer the customer to a person.

> **No warranty terms are set up in the package.** The one packaged record is an
> example for a product family that you are unlikely to have. Until you add your
> own terms, the agent says that cover can't be confirmed. Warranty law differs
> by country, so ask your legal team to approve the terms and the wording.

### What it can do

- Confirms the customer with an emailed code.
- Registers a product, and says whether it is under warranty.
- Opens a warranty claim after a yes.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                                             | The agent answers                                                                                                               | Saved in Salesforce           |
| ----------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- | ----------------------------- |
| _(after the code)_ Register my Test Kettle, serial K-5005, bought on 5 January 2026 | Product: Test Kettle<br>Serial number: K-5005<br>Purchase date: 5 Jan 2026<br>Registered to: Sam Sample<br>Shall I register it? | Nothing                       |
| Yes                                                                                 | Your kettle is registered.                                                                                                      | One asset                     |
| It stopped heating. _(then yes to the details shown)_                               | Opened warranty claim 00001234. A person will review it and decide what happens next.                                           | One case, linked to the asset |
| Will I get a new one?                                                               | I can't promise that. A person decides on every claim.                                                                          | Nothing                       |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                                                        | Type                      | Purpose                                                                                                                      |
| -------------------------------------------------------------------------------- | ------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Warranty_Registration`                                       | Agent Script              | Verification gate, router, `product_registration`, `warranty_cover`, `warranty_claim`, a welcome and an off-topic step.      |
| `objects/WP_Warranty_Term__mdt`, `customMetadata/`                               | Custom metadata           | **Your warranty terms. Add these first.** One harmless example is included.                                                  |
| `classes/WP_GetToday`                                                            | Invocable Apex            | Gives the agent today's date, so "last Tuesday" becomes the right day.                                                       |
| `classes/WP_CheckRegistration`, `WP_RegisterProduct`                             | Invocable Apex            | Check a registration, and save it as an asset once the customer agrees.                                                      |
| `classes/WP_GetMyProducts`                                                       | Invocable Apex            | Lists the customer's own products with their cover. Read-only.                                                               |
| `classes/WP_CheckClaim`, `WP_OpenClaim`                                          | Invocable Apex            | Check a claim, and open it as a case once the customer agrees.                                                               |
| `classes/WP_RegistrationChecker`, `WP_ClaimChecker`                              | Apex                      | The rules. Used when something is proposed and again when it is saved.                                                       |
| `classes/WP_WarrantyTerms`, `WP_ProductFinder`, `WP_CustomerProducts`, `WP_Text` | Apex                      | Calculate cover, search the catalogue, load the customer's own products, and word dates.                                     |
| `classes/WP_*Test`, `WP_TestData`                                                | Apex tests                | 65 tests, including other customers' records, duplicates and a minimum-access user.                                          |
| `objects/Asset/fields/WP_Serial_Key__c`                                          | Custom field              | The serial number without spaces or punctuation. It is unique, so the database itself refuses a second registration.         |
| `objects/Case/fields/WP_Warranty_Claim__c`                                       | Custom field              | Marks a case as a warranty claim.                                                                                            |
| `flows/`, `OtpGenerator`, `objects/Contact`                                      | Flows, Apex, test, fields | The identity check. The same files as in `Returns_Refunds` and the other agents that verify customers.                       |
| `permissionsets/WP_Warranty_Registration_Access`                                 | Permission set            | For the agent user: the Apex actions, the flows and the contact verification fields. No access to assets, products or cases. |

### Why custom metadata for the terms

Terms are settings, not customer data. Custom metadata moves between orgs with
your other setup, and changes to it appear in the Setup Audit Trail. The agent
user needs no access to it. A custom object would suit you better if many people
outside the admin team edit terms.

### Why the agent user has no asset access

A serial number must be compared with every customer's products, but the agent
user should not be able to read them. So only the Apex classes reach assets. They
limit what they return to the contact who passed the email check.

## External Dependencies

- **Agentforce** turned on, with an **agent user**.
- **An account on each customer's contact.** Salesforce does not allow an asset
  for a contact without one. For those customers the agent offers a person
  instead. Not tested with
  person accounts.
- **Email** set up so that the code reaches the customer. See
  [Design patterns](../../docs/DESIGN-PATTERNS.md#email).
- **Access to contacts.** The verification flows run as the agent user. If
  contacts are Private in your org, share them with that user, with edit access.
  If you have automation on contacts that changes other records, such as
  accounts, the agent user needs access to those too. Otherwise no code can be
  sent.

Assets, products and cases are standard, and work in a free Developer Edition
org.

## Deploy

1. In the `.agent` file, replace `__AGENT_USER_PLACEHOLDER__` with your agent
   user's username.
2. Deploy to a sandbox or Developer Edition org first:

   ```bash
   sf project deploy start -d agents/Warranty_Registration --target-org <your-org-alias>
   ```

If you already use another agent with the same identity check, the shared files
are identical, so either one can be deployed first.

## Post-Deploy Configuration

1. **Warranty terms**: in **Setup → Custom Metadata Types → Warranty Term →
   Manage Records**, add one record for each product code or product family.

   | Field                        | Example              | Meaning                                                                                     |
   | ---------------------------- | -------------------- | ------------------------------------------------------------------------------------------- |
   | Product Code                 | `EK-1`               | The product this term is for. It wins over a term for the family.                           |
   | Product Family               | `Kitchen`            | Used when Product Code is blank.                                                            |
   | Months of Cover              | 24                   | Counted from the purchase date. See below.                                                  |
   | Purchased From, Purchased To | 1 Jul 2025, blank    | Which purchases the term is for. Use these when your terms change, and keep the old record. |
   | Included, Not Included       | Faults in the motor. | Customers see this text, so keep internal notes out of it.                                  |

   A product bought on 5 March 2026 with 24 months is covered up to and including
   5 March 2028. If two terms fit the same product code (or family) and purchase
   date, the agent treats cover as not confirmed.

2. **Products**: customers can register any **active** product. Fill in
   **Product Code** and **Product Family**, because the terms use them.
3. **Products that are already registered**: the agent shows assets whose
   **Contact** is the customer. Fill in **Serial Key** on existing assets with
   the serial number in capitals, letters and digits only. Without it, a serial number typed with other spaces or dashes is not always recognised.
4. **Permission set**: assign `WP_Warranty_Registration_Access` to the agent user
   only.
5. **Who gets the claim**: the agent runs your active **case assignment rule**.
   Add an entry for cases where **Warranty Claim** is ticked. Without a matching
   entry, the case goes to your default case owner.
6. **Your team's view**: give service staff access to **Warranty Claim** and
   **Serial Key**, and add them to the page layouts. If staff open claims
   themselves, they should tick **Warranty Claim**, so the agent sees it.
7. **Transfer to a person**: set up a messaging channel and an escalation flow.
   Without them, the agent cannot transfer anyone.
8. **Publish and activate**:

   ```bash
   sf agent publish authoring-bundle --api-name Warranty_Registration --target-org <your-org-alias>
   sf agent activate --api-name Warranty_Registration --target-org <your-org-alias>
   ```

### Limits

- **Proof of purchase is not checked.** The serial number and the purchase date
  are what the customer typed, and cover is calculated from them. The asset and
  the case both say so. Check the receipt before you accept a claim.
- **Serial numbers** are checked for length and characters only, not against a
  list of numbers you have made. One serial number can be registered once, even
  for different products.
- If a serial number belongs to someone else, the customer gets a neutral message
  and the offer of a person. It doesn't give the reason, but a determined person
  could still guess it.
- "Today" follows the agent user's time zone. A customer in a later time zone may
  have to wait a few hours to register something bought that day.
- Only the 20 newest purchases are listed, and claims can be opened only for
  listed products.
- Products are found by contact. Products held only by the account are not shown.
- The agent can't change or remove a registration.
- The names and codes of active products can be seen by any verified customer who
  searches for them.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md). To run the Apex tests:

```bash
sf apex run test --tests WP_RegistrationTest --tests WP_CoverTest --tests WP_ClaimTest --tests WP_AccessTest --tests OtpGeneratorTest --wait 10 --result-format human --target-org <your-org-alias>
```

Registering and claiming need a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
