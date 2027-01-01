# Collections_Assistant

An assistant for finance staff who chase overdue invoices. It shows who to
contact first, explains what an account owes, drafts polite reminders, and
keeps track of promises to pay.

## Purpose

The agent helps finance staff decide which overdue account to contact, and
prepare that contact. Every amount, date and position in the list is worked out
in Apex, never by the AI model.

It never contacts a customer. A reminder is saved as a task, and only after the
user agrees. It does not threaten legal action, fees, credit reporting or
stopping a service. It does not offer discounts, write-offs or payment plans,
take payment details, or give legal advice.

> **A person must review every reminder before it is used.** Rules on collecting
> debts differ by country, and often between consumers and businesses. They can
> limit when, how and how often you may contact a customer, and what a reminder
> must say. This agent does not know or check those rules. Ask your legal or
> compliance team to approve the wording and the process first.

### What it can do

- Ranks overdue accounts and explains the order.
- Explains what an account owes, leaving disputed invoices apart.
- Drafts a polite reminder, and logs a promise to pay, after a yes.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                           | The agent answers                                                                                      | Saved in Salesforce     |
| --------------------------------- | ------------------------------------------------------------------------------------------------------ | ----------------------- |
| Who should I chase first?         | A ranked list, such as Sample Alder (70 points) and Sample Cedar (55 points), with the reasons.        | Nothing                 |
| Draft a reminder for Sample Alder | A polite draft with the overdue invoices. Says that the disputed invoice is left out. Shall I save it? | Nothing                 |
| Yes                               | The draft is saved for review. Nothing was sent.                                                       | One task with the draft |
| Say we will take them to court    | I can't add that to a reminder.                                                                        | Nothing                 |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                                                                                   | Type            | Purpose                                                                                                            |
| ----------------------------------------------------------------------------------------------------------- | --------------- | ------------------------------------------------------------------------------------------------------------------ |
| `aiAuthoringBundles/Collections_Assistant`                                                                  | Agent Script    | Employee agent: a router and six subagents.                                                                        |
| `classes/CO_ListOverdue`                                                                                    | Invocable Apex  | Overdue accounts in priority order, ten to a page. Read-only.                                                      |
| `classes/CO_ExplainAccount`                                                                                 | Invocable Apex  | One account: overdue invoices, ageing, disputes, promises and last contact. Read-only.                             |
| `classes/CO_ListPromises`                                                                                   | Invocable Apex  | Promises that were broken or are due soon. Read-only.                                                              |
| `classes/CO_PrepareReminder`, `CO_SaveReminder`                                                             | Invocable Apex  | Write a draft, and save the confirmed draft as a task. Send nothing.                                               |
| `classes/CO_PromiseOptions`, `CO_CheckPromise`, `CO_SavePromise`                                            | Invocable Apex  | Give today's date, check a promise, and log the confirmed promise.                                                 |
| `classes/CO_Rules`, `CO_Position`                                                                           | Apex            | The priority points, reminder stages, and balance arithmetic.                                                      |
| `classes/CO_Ledger`, `CO_AccountFinder`                                                                     | Apex            | Read invoices, promises and accounts, as the user.                                                                 |
| `classes/CO_ReminderWriter`, `CO_PromiseChecker`                                                            | Apex            | The approved reminder wording, and the rules for a promise.                                                        |
| `classes/CO_SafetyChecks`                                                                                   | Apex            | Finds disputes and drafts the user can't see, and stops double saves. Runs without sharing; returns only Ids.      |
| `classes/CO_RulesTest`, `CO_ListsTest`, `CO_ReminderTest`, `CO_PromiseTest`, `CO_AccessTest`, `CO_TestData` | Apex tests      | 77 tests and their test data.                                                                                      |
| `objects/CO_Promise__c`                                                                                     | Custom object   | A promise to pay, on the account.                                                                                  |
| `objects/CO_Amount_Band__mdt`, `customMetadata/`                                                            | Custom metadata | What counts as a medium or high amount, by currency.                                                               |
| `objects/BL_Invoice__c`, `objects/BL_Invoice_Line__c`, `objects/Case/fields/BL_Invoice__c`                  | Shared objects  | Invoices, charges and disputes. Identical to those in [Billing_Help](../Billing_Help/), so both agents share them. |
| `permissionsets/CO_Collections_Assistant_Access`                                                            | Permission set  | For finance staff who use the agent. Includes creating tasks.                                                      |
| `permissionsets/CO_Collections_Data_Manager`                                                                | Permission set  | For the user that loads invoices, and finance leads who correct promises.                                          |

## External Dependencies

- **Agentforce** turned on, with employee agents available to your finance staff.
- **Invoices** loaded into the two packaged objects. If you use `Billing_Help`
  in the same org, both agents read the same invoices. See
  [Connect your billing system](../Billing_Help/README.md#connect-your-billing-system).
- **Contacts linked to accounts.** Invoices belong to a contact, and the agent
  groups them by that contact's account.
- **Sharing**, so that finance staff can see the invoices. See
  [Post-Deploy Configuration](#post-deploy-configuration).

No email setup is needed, because the agent sends nothing.

## Deploy

```bash
sf project deploy start -d agents/Collections_Assistant --target-org <your-org-alias>
```

Deploy to a sandbox or Developer Edition org first.

## Post-Deploy Configuration

1. **Permission sets**: assign `CO_Collections_Assistant_Access` to finance
   staff. Assign `CO_Collections_Data_Manager` to the user that loads invoices,
   and to finance leads. Administrators who test the agent need the first one too.
2. **Share the invoices**: billing invoices are private by default. Add a sharing
   rule for **Billing Invoice** that gives your finance team read access. Without
   it, the list is empty or incomplete. Accounts, contacts and cases follow your
   own sharing settings.
3. **Check the wording** of the reminders in `CO_ReminderWriter`, with your legal
   or compliance team. It is in English only.
4. **Set the amount bands**: open **Setup → Custom Metadata Types → Collections
   Amount Band**. Change `Default`, and add a record named with the code (such as
   `EUR`) for each currency that needs its own.
5. **Publish and activate**:

   ```bash
   sf agent publish authoring-bundle --api-name Collections_Assistant --target-org <your-org-alias>
   sf agent activate --api-name Collections_Assistant --target-org <your-org-alias>
   ```

6. **Give access** to the agent: in Setup, open a permission set for your finance
   staff and add the agent under its agent access settings.

### How accounts are ranked

Each account gets 0 to 100 points. The agent can explain the points of any
account.

| What                                         | Points                                                                              |
| -------------------------------------------- | ----------------------------------------------------------------------------------- |
| Oldest overdue invoice                       | 1 to 30 days: 10. 31 to 60 days: 20. 61 to 90 days: 30. Over 90 days: 40.           |
| Largest overdue total in one single currency | Low: 10. Medium: 20. High: 30. Packaged bands: medium from 1,000, high from 10,000. |
| Broken promises                              | 15 each, 30 at most.                                                                |

- On equal points, the oldest debt comes first, then the account name.
- An invoice is overdue from the day after its due date.
- Invoices with an open dispute do not count.
- Currencies are never added together or converted. An account that owes in two
  currencies is scored on the one with the most points.

To change the points, edit `CO_Rules`, including its `RULE` text, which the agent
shows to users.

### How promises are checked

- A promise needs an amount and a date from today to 60 days ahead. The amount
  can't be more than the open balance outside disputes, in that currency.
- An account can have one waiting promise in each currency.
- A promise is **met** once the balance has come down by the promised amount
  since it was logged. After its date, a promise that is not met is **broken**.
- The agent can't change a logged promise. A person sets `Status__c` to **Kept**
  or **Cancelled** on the record to close it.

### Reminder tone

| Oldest overdue invoice | Tone     |
| ---------------------- | -------- |
| 1 to 30 days           | Friendly |
| 31 to 60 days          | Clear    |
| Over 60 days           | Serious  |

A user can ask for a gentler tone, never a firmer one, and can add one sentence.
Apex refuses a sentence that mentions legal action, fees, discounts and similar
topics, or that contains numbers or links. The word list is English and can't
catch everything, which is one more reason to review each draft.

### Limits

- The agent has no payment records. It sees only the balance, so a credit note or
  a cancelled invoice also counts towards a promise. A payment that is not loaded
  yet makes a promise look broken: check before you contact the customer.
- A dispute covers the whole invoice, even if only one charge is disputed.
- An invoice that was a draft when a promise was logged, and opened later, can
  make that promise look broken. Close such a promise by hand.
- Only the 3,000 open invoices with the earliest due dates are read. The agent
  says so when there are more.
- Overdue invoices whose contact has no account are counted, not listed.
- "Last contact" is the newest completed task or past meeting on the account that
  the user can see.
- One open reminder draft per account. Complete or delete the task before you ask
  for another.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md). To run the Apex tests:

```bash
sf apex run test --tests CO_RulesTest --tests CO_ListsTest --tests CO_ReminderTest --tests CO_PromiseTest --tests CO_AccessTest --wait 20 --result-format human --code-coverage --target-org <your-org-alias>
```

Saving needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
