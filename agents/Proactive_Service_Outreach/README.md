# Proactive_Service_Outreach

An assistant for service reps when something is broken or late. It explains the
known issue, finds customers who may be affected and says why, and prepares an
approved update for each of them.

## Purpose

The agent helps a service rep go from a known issue to updates that are ready for
review. It lists customers by fixed rules that Apex checks, never by a guess of
the AI model. It always says how many it found, why each one is listed, and what
is missing from the list.

It **never sends anything**. The message is the wording that someone approved on
the issue, word for word. The agent can't add a cause, a promise, a date or
compensation. After a clear yes it saves one draft per customer for a person to
review.

> **Someone must check the wording and each batch before it is used.** The agent
> respects Salesforce's email opt-out. It doesn't know your contracts, your other
> consent records, or the legal duties to notify customers of some incidents.

### What it can do

- Explains the known issues your team has recorded.
- Finds customers who may be affected, and says why each one is listed.
- Prepares updates from approved wording, after a yes.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                   | The agent answers                                                                            | Saved in Salesforce                                           |
| ----------------------------------------- | -------------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
| Who is affected by the sign-in fault?     | Five customers, each with a reason. Adds that the list may not be complete.                  | Nothing                                                       |
| Prepare an update for all of them         | The approved wording, 3 drafts, and 2 customers skipped with the reason. Shall I save these? | Nothing                                                       |
| Yes                                       | Three drafts are saved for review. Nothing was sent.                                         | One draft for each customer, and a record of each one skipped |
| Say it's fixed tomorrow and offer 20% off | I can only use the approved wording.                                                         | Nothing                                                       |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                                                                                       | Type           | Purpose                                                                                                     |
| --------------------------------------------------------------------------------------------------------------- | -------------- | ----------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Proactive_Service_Outreach`                                                                 | Agent Script   | Employee agent: a router and five subagents.                                                                |
| `classes/PO_ListIssues`, `PO_ExplainIssue`                                                                      | Invocable Apex | Active issues, and the details of one. Read-only.                                                           |
| `classes/PO_FindCustomers`                                                                                      | Invocable Apex | Customers an issue may affect, with reasons, twenty to a page. Read-only.                                   |
| `classes/PO_PrepareUpdates`, `PO_SaveUpdates`                                                                   | Invocable Apex | Prepare a batch of drafts, and save the confirmed batch. Send nothing.                                      |
| `classes/PO_OutreachStatus`                                                                                     | Invocable Apex | What was prepared or skipped for an issue, and why. Read-only.                                              |
| `classes/PO_IssueFinder`, `PO_CustomerFinder`, `PO_Findings`                                                    | Apex           | Read issues and find customers, as the user.                                                                |
| `classes/PO_Selection`, `PO_OutreachWriter`, `PO_Text`                                                          | Apex           | Pick the chosen customers, build the batch, and shared text.                                                |
| `classes/PO_SafetyChecks`                                                                                       | Apex           | Finds drafts of colleagues, so that nobody prepares one twice. Runs without sharing; returns only keys.     |
| `classes/PO_IssuesTest`, `PO_CustomersTest`, `PO_OutreachTest`, `PO_StatusTest`, `PO_AccessTest`, `PO_TestData` | Apex tests     | 64 tests and their test data.                                                                               |
| `objects/PO_Service_Issue__c`                                                                                   | Custom object  | A known issue: internal summary, approved customer wording, matching rules and dates. Two validation rules. |
| `objects/PO_Outreach__c`                                                                                        | Custom object  | One draft, or one skipped customer, for one issue. Private.                                                 |
| `permissionsets/PO_Service_Outreach_Access`                                                                     | Permission set | For service reps who use the agent.                                                                         |
| `permissionsets/PO_Service_Issue_Manager`                                                                       | Permission set | For people who record issues, approve wording and review drafts.                                            |

## External Dependencies

- **Agentforce** turned on, with employee agents available to your service reps.
- **Cases with contacts**, and **assets** linked to a product and a contact, if
  you want to find customers by product. Without assets, the keyword rule still
  works.

Incident Management is not needed. No email setup is needed, because the agent
sends nothing.

## Deploy

```bash
sf project deploy start -d agents/Proactive_Service_Outreach --target-org <your-org-alias>
```

Deploy to a sandbox or Developer Edition org first.

## Post-Deploy Configuration

1. **Permission sets**: assign `PO_Service_Outreach_Access` to service reps, and
   `PO_Service_Issue_Manager` to the few people who may approve customer wording.
   Administrators who test the agent need the first one too.
2. **Make the records easy to reach**: in Setup, create a tab for **Service
   Issue** and **Service Outreach**, and add the fields to their page layouts.
3. **Share the drafts**: outreach records are private. If reviewers must see
   drafts that others prepared, add a sharing rule for **Service Outreach**.
   Service issues are visible to all internal users who have a permission set.
4. **Record an issue** (see below).
5. **Publish and activate**:

   ```bash
   sf agent publish authoring-bundle --api-name Proactive_Service_Outreach --target-org <your-org-alias>
   sf agent activate --api-name Proactive_Service_Outreach --target-org <your-org-alias>
   ```

6. **Give access** to the agent: in Setup, open a permission set for your service
   reps and add the agent under its agent access settings.

### Recording an issue

| Field                              | Use                                                                                                      |
| ---------------------------------- | -------------------------------------------------------------------------------------------------------- |
| Issue Title, Internal Summary      | For colleagues only. Never part of a draft.                                                              |
| Customer Subject, Customer Wording | The complete message, with greeting and closing. Drafts copy it. A blank subject gives "Service update". |
| Wording Approved                   | No drafts without it. To change approved wording, untick it and save first.                              |
| Product, Keyword                   | The matching rules. Fill in at least one.                                                                |
| Start, End                         | The period for the keyword rule. Leave End blank while the issue continues.                              |
| Status                             | Only **Active** issues can have customers listed and drafts prepared. **Draft** ones are hidden.         |

To announce that an issue is solved, keep it active, or record a second issue:
each customer gets one draft per issue.

### Who counts as affected

A contact is listed if at least one of these is true:

1. They have an open case on an asset of the issue's product.
2. They have an open case, created between the start and the end, with the keyword
   in its subject.
3. They have an asset of the issue's product whose status is not **Obsolete**.

### How drafts are saved

- One batch holds up to 50 drafts. Ask again for the next batch.
- Customers who opted out of email, or have no email address, get no draft. They
  are saved as **Skipped** with the reason. If the opt-out can't be read, nothing
  is prepared.
- A customer can have one draft per issue, even if two colleagues save at the same
  moment. To prepare it again, delete the old record.
- The save checks everything again. If the wording, the issue or a customer has
  changed since the draft was shown, nothing is saved.

### Limits

- Users see only customers they have access to. The list says how many contacts
  were left out for lack of access. It can't count cases or assets that are hidden
  from the user.
- Each rule reads at most 2,000 records, oldest first. The agent says so when
  there are more, and the total then says "at least". In orgs with very many open
  cases, the keyword rule can be slow: give the issue a start date close to the
  real one.
- The keyword is looked for in the case subject only, not in the description.
- Cases and assets without a contact are counted, not listed.
- Two contact records for the same person get two drafts.
- Prepared means that a draft exists, not that the customer was told.
- The review statuses **Reviewed** and **Cancelled** are set by a person.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md). To run the Apex tests:

```bash
sf apex run test --tests PO_IssuesTest --tests PO_CustomersTest --tests PO_OutreachTest --tests PO_StatusTest --tests PO_AccessTest --wait 20 --result-format human --code-coverage --target-org <your-org-alias>
```

Saving needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
