# Service_Rep_Assistant

## Purpose

An internal assistant for **customer service reps**. Give it a case number and it
summarizes the case, suggests next steps and drafts a reply. Once the rep
confirms, it saves a note or a draft on the case as an internal comment.

It never contacts the customer, and it cannot change or close a case.

### What it can do

- Summarizes a case and marks what is internal.
- Suggests next steps with reasons.
- Drafts a reply, and saves a note or draft on the case after a yes.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                     | The agent answers                                                           | Saved in Salesforce                                  |
| --------------------------- | --------------------------------------------------------------------------- | ---------------------------------------------------- |
| Summarize case 00001234     | What the customer needs, what has happened, the status and the open points. | Nothing                                              |
| Draft a reply               | A draft without internal information. Nothing was sent.                     | Nothing                                              |
| Save that draft on the case | Shows the case and the full text. Shall I save it?                          | Nothing                                              |
| Yes                         | Saved as an internal comment.                                               | One internal comment headed "DRAFT REPLY - NOT SENT" |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Folder                  | Component                       | Purpose                                                                                                         |
| ----------------------- | ------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/`   | `Service_Rep_Assistant`         | Agent Script: a router, four subagents and two guardrails                                                       |
| `classes/`              | `SR_CaseContext`                | Reads the case, its last 10 comments, last 5 emails and open tasks                                              |
| `classes/`              | `SR_RelatedCases`               | Lists other cases from the same customer, and closed cases with a similar subject                               |
| `classes/`              | `SR_SaveNote`                   | Saves the confirmed text as an internal case comment                                                            |
| `classes/`              | `SR_CaseFinder`                 | Finds a case by Id or case number. Used by the other classes                                                    |
| `classes/`              | `SR_ServiceRepTest`             | Apex tests                                                                                                      |
| `genAiPromptTemplates/` | `SR_NextSteps`, `SR_ReplyDraft` | Write the suggested steps and the draft reply                                                                   |
| `permissionsets/`       | `Service_Rep_Assistant_Access`  | Access to the classes, read access to cases, contacts and accounts, and the edit access case comments depend on |

It uses standard objects only.

## How it protects customers

- **Internal comments stay internal.** The draft reply is written only from the
  case fields, public comments and emails. Internal comments and tasks are not
  sent to that prompt.
- **Saving needs a clear yes.** The agent shows the case and the exact text
  first. The script then saves that stored text, not a new version of it. See
  [Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).
- **It sees only what the rep can see.** All reads and writes use the signed-in
  user's permissions.
- **Case text is not trusted.** The prompts treat it as information, not as
  instructions. This lowers the risk of misleading text but does not remove it,
  so reps must read each draft before they send it.

## External Dependencies

- **Agentforce and Einstein** turned on, with prompt templates available.
- **Case comments** in use. Emails appear only if Email-to-Case or case emails
  are in use.
- This is an **employee agent**. It runs as the signed-in user and needs no agent
  user or messaging channel.

## Deploy

```bash
sf project deploy start -d agents/Service_Rep_Assistant -o <your-org-alias>
sf agent publish authoring-bundle --api-name Service_Rep_Assistant -o <your-org-alias>
sf agent activate --api-name Service_Rep_Assistant -o <your-org-alias>
```

Deploy to a sandbox, scratch or Developer Edition org first.

## Post-Deploy Configuration

1. **Permission set**: assign `Service_Rep_Assistant_Access` to each rep.
   Salesforce requires Edit on Case to add a comment. The agent itself has no
   action that edits a case.
2. **Agent access**: give those reps access to the agent in Setup.
3. **Comment notifications**: check your Support Settings. If case owners are
   notified of new comments, saving a note can email the owner. It does not email
   the customer.
4. **Reply style**: edit `SR_ReplyDraft` to match your tone. See
   [Prompt templates](../../docs/DESIGN-PATTERNS.md#prompt-templates) first.

## Limits

- It works on one case at a time. It cannot list or search a queue.
- Similar cases are matched by words in the subject, not by meaning.
- A comment can hold 4,000 bytes. Longer text is refused, not cut.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md) for the live test script.

```bash
sf apex run test --tests SR_ServiceRepTest --wait 10 --result-format human
```

## Owner

Salesforce Agent Library maintainers
