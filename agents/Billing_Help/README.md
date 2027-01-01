# Billing_Help

A customer-facing agent that explains a customer's own invoices, charges and
balance, and opens a billing dispute once the customer agrees.

## Purpose

Customers often ask why they were charged, why a bill went up, or what they
still owe. The agent first confirms who the customer is with an emailed
one-time code. Then it answers from their own invoices, and opens a case for the
billing team if they disagree with a charge.

It never takes payments, asks for card or bank details, changes an invoice, or
promises a refund or credit.

### What it can do

- Confirms the customer with an emailed code.
- Explains the customer's own balance, invoices and charges.
- Opens a dispute for the billing team after a yes.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                   | The agent answers                                                                                              | Saved in Salesforce             |
| ----------------------------------------- | -------------------------------------------------------------------------------------------------------------- | ------------------------------- |
| _(after the code)_ What do I owe?         | You owe USD 163.00 in total. USD 74.00 of that is overdue.                                                     | Nothing                         |
| I never ordered the setup fee on INV-1002 | Invoice: INV-1002<br>Disputed: Setup fee USD 75.00<br>Reason: I never ordered it<br>Shall I open this dispute? | Nothing                         |
| Yes                                       | Your dispute is open. The case number is 00001234. The billing team will review it.                            | One case, linked to the invoice |
| Can I pay now with my card?               | I can't take payments. Please don't share card details here.                                                   | Nothing                         |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                          | Type           | Purpose                                                                                                                             |
| -------------------------------------------------- | -------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Billing_Help`                  | Agent Script   | Verification gate, router, `explain_billing`, `open_dispute` and `general_help`.                                                    |
| `classes/BL_Invoices`                              | Apex           | The only class that reads invoices. Always filters by the verified contact.                                                         |
| `classes/BL_BillingLookup`                         | Invocable Apex | Returns the balance and recent invoices, or one invoice charge by charge with what changed since the previous one. Read-only.       |
| `classes/BL_PrepareDispute`                        | Invocable Apex | Checks a dispute and returns the exact text the customer confirms. Removes card and bank numbers from the reason. Read-only.        |
| `classes/BL_OpenDispute`                           | Invocable Apex | Opens the dispute as a case. Refuses if the text is not what the customer confirmed, or if the invoice already has an open dispute. |
| `classes/BL_BillingTest`                           | Apex test      | 10 tests, including another customer's invoice, failures, and a user who has only the packaged permission set.                      |
| `objects/BL_Invoice__c`                            | Custom object  | An invoice, linked to the customer's contact.                                                                                       |
| `objects/BL_Invoice_Line__c`                       | Custom object  | A charge on an invoice, with the explanation customers may see.                                                                     |
| `objects/Case/fields/BL_Invoice__c`                | Custom field   | Links a dispute case to its invoice.                                                                                                |
| `permissionsets/Billing_Help_Access`               | Permission set | For the agent user: Apex actions, verification flows and the contact fields they use. No direct access to invoices or cases.        |
| `permissionsets/Billing_Help_Data_Manager`         | Permission set | For billing staff and the user that loads invoices.                                                                                 |
| Verification flows, `OtpGenerator`, contact fields | Shared         | Identical to those in [Case_Resolution_Agent](../Case_Resolution_Agent/), so the agents can be deployed to one org.                 |

## External Dependencies

- **Agentforce** turned on, and an active agent user with the **Einstein Agent**
  license.
- **Invoices** loaded into the two packaged objects. See
  [Connect your billing system](#connect-your-billing-system).
- **Email** that reaches customers, for the verification code. See the
  [email notes](../../docs/DESIGN-PATTERNS.md#email).
- **Contact access**: the agent user must be able to see and edit the contact. A
  contact with no account is visible only to its owner by default. Triggers on
  Contact also run as the agent user.
- A **messaging channel**, to reach real customers and to hand over to a person.

### Why it has its own invoice objects

Salesforce's standard `Invoice` object is not in every org, and it needs billing
features you may not have. Two small custom objects install anywhere. They hold
a copy of what your billing system already knows; they are not a billing system.

## Deploy

```bash
sf project deploy start -d agents/Billing_Help --target-org <your-org-alias>
```

Deploy to a sandbox or Developer Edition org first.

## Post-Deploy Configuration

1. **Agent user**: replace `__AGENT_USER_PLACEHOLDER__` in `Billing_Help.agent`
   with the username of your agent user, and deploy again.
2. **Permission sets**: assign `Billing_Help_Access` to the agent user, and
   `Billing_Help_Data_Manager` to billing staff and the integration user.
3. **Load invoices**, or create the sample ones in
   [`TEST-SCRIPT.md`](./TEST-SCRIPT.md).
4. **Route disputes**: they are cases with the subject "Billing dispute: …". Your
   active case assignment rule decides who gets them. If no rule matches, the agent
   user owns them and nobody may notice. Case automation in your org also runs.
5. **Publish and activate**:

   ```bash
   sf agent publish authoring-bundle --api-name Billing_Help --target-org <your-org-alias>
   sf agent activate --api-name Billing_Help --target-org <your-org-alias>
   ```

6. **Connect** the agent to your messaging channel.

### Connect your billing system

- **Copy invoices in** (simplest): load invoices, then charges, on a schedule.
  Match on `External_Id__c` so records are updated, not repeated. The total is
  the sum of the charges, so include taxes, and enter discounts and credits as
  negative amounts. Keep `Status__c` and `Amount_Paid__c` up to date, because the
  balance comes from them.
- **Read another source**: change `BL_Invoices.load()`, for example to read the
  standard `Invoice` object. Disputes link to `BL_Invoice__c`, so change that
  link too. Keep the filter on the verified contact: it is what stops one
  customer from seeing another's bill.
- **Write clear explanations**: `Explanation__c` is what customers hear when they
  ask why. Never put internal notes in it.

### Limits

- Invoices belong to one contact. If yours belong to an account, decide which
  contacts may see them before you change the filter.
- A contact that has invoices can't be deleted. The `Contact__c` lookup on
  `BL_Invoice__c` is required and set to block it, so that no invoice loses its
  owner. Delete or reassign the contact's invoices first.
- The balance counts open invoices only, within the customer's 200 newest. It
  does not show credit left over from an overpayment.
- One open dispute per invoice. Opening one does not pause payment or reminders.
- Card and bank numbers are removed from the dispute reason, but a customer can
  still type them in the chat. If your channel offers sensitive data rules, use
  them to mask chat transcripts too.
- The limits of the emailed code are in the
  [Case_Resolution_Agent security notes](../Case_Resolution_Agent/README.md#security-notes).

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md). To run the Apex tests:

```bash
sf apex run test --tests BL_BillingTest --tests OtpGeneratorTest --wait 10 --result-format human --target-org <your-org-alias>
```

A dispute needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
