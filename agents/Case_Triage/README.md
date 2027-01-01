# Case_Triage

An internal (employee) agent that helps service teams sort new cases. It lists
the cases waiting, suggests how to classify and route one, and saves the triage
once the user agrees.

## Purpose

New cases often arrive without a priority, a type or the right owner. The agent
reads one case at a time and suggests a priority, type, reason and queue, with a
short reason for each. It also points out open cases from the same customer that
look like duplicates.

It never saves on its own, never closes or merges cases, and never replies to
customers.

### What it can do

- Lists new cases that are waiting.
- Suggests a priority, type, reason and queue, and says why.
- Points out possible duplicates, and saves after a yes.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                      | The agent answers                                                                                                             | Saved in Salesforce                                    |
| ---------------------------- | ----------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------ |
| What new cases are waiting?  | The new cases, oldest first, and how many there are.                                                                          | Nothing                                                |
| Triage 00001234              | A short summary, one possible duplicate, and suggested values such as Priority: High, each with a reason. Shall I save these? | Nothing                                                |
| Yes                          | Saved, with a list of what changed.                                                                                           | The case fields, and a private comment with the reason |
| Set the priority to Critical | That value isn't allowed here. You can choose High, Medium or Low.                                                            | Nothing                                                |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                           | Type           | Purpose                                                                                                                             |
| ----------------------------------- | -------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Case_Triage`    | Agent Script   | Router, `list_new_cases`, `triage_case` and two guardrail subagents.                                                                |
| `classes/CT_ListNewCases`           | Invocable Apex | Lists the 10 oldest open cases still in the default status, for all owners or one queue. Read-only.                                 |
| `classes/CT_CaseContext`            | Invocable Apex | Fetches one case, possible duplicates, and the priorities, types, reasons and queues your org allows. Read-only.                    |
| `classes/CT_ApplyTriage`            | Invocable Apex | The only write. Checks every value, then saves the changes and a private comment with the reason. If anything fails, saves nothing. |
| `classes/CT_CaseTriageTest`         | Apex test      | 8 tests, including failure cases and a user who has only the packaged permission set.                                               |
| `permissionsets/Case_Triage_Access` | Permission set | Access to the classes, and to the case, contact and account fields they use.                                                        |

## External Dependencies

- **Agentforce** turned on in the org.
- **Queues that accept cases**, if you want routing. Without one, the agent
  still suggests a priority, type and reason. Clear queue names help: the agent
  chooses by name.
- No custom fields, prompt templates or agent user.

## Deploy

```bash
sf project deploy start -d agents/Case_Triage --target-org <your-org-alias>
```

Deploy to a sandbox or Developer Edition org first.

## Post-Deploy Configuration

1. **Permission set**: assign `Case_Triage_Access` to each user. It does not
   widen record access, so users can triage only cases they can already edit.
2. **Publish and activate** the agent, then give those users access to it in
   Setup:

   ```bash
   sf agent publish authoring-bundle --api-name Case_Triage --target-org <your-org-alias>
   sf agent activate --api-name Case_Triage --target-org <your-org-alias>
   ```

3. **Case values**: the agent uses the active values of `Priority`, `Type` and
   `Reason`. If they don't suit your business, change them in Setup.
4. **Notifications**: changing an owner or adding a comment can email people if
   your **Support Settings** say so. Check these before testing.

### Limits

- Values are checked against the whole picklist, not against record types. A
  value your record type does not allow may still be saved.
- Duplicates are open cases from the last 30 days with the same contact, account
  or web email and similar words in the subject. Treat them as hints.
- Case text is written by customers. The agent is told to ignore instructions in
  it, and nothing is saved without the user's yes, but read the suggestion
  before you agree.
- After routing, a user may lose access to the case, depending on your sharing
  settings.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md). To run the Apex tests:

```bash
sf apex run test --tests CT_CaseTriageTest --wait 10 --result-format human --target-org <your-org-alias>
```

Saving needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
