# Prospect_Research

## Purpose

An internal assistant for **sellers** preparing a first outreach. Give it an
account, contact or lead and it writes a brief from Salesforce data, suggests
reasons to reach out, and drafts a short first email. After a clear yes, it saves
the draft as a task on the contact or lead.

It never sends email, and it uses **only Salesforce data**: no web research, no
news and no guesses about the company or person.

### Which sales agent do I need?

| Agent                                        | Use it to                                                                                                                                     | Writes to Salesforce                         |
| -------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------- |
| `Prospect_Research`                          | Prepare a **first outreach** to an account, contact or lead: find it by name, see what is known and missing, pick a reason, draft an email    | One task with the draft, after a yes         |
| [Executive_Briefing](../Executive_Briefing/) | Prepare a leader for a **meeting with a customer**: account, revenue and cases, with talking points. Accounts only, by Id, and no email draft | Nothing                                      |
| [Lead_Nurturing](../Lead_Nurturing/)         | **Work a lead** you are already in touch with: qualify it, book meetings, **send** follow-ups, and change its status, score or owner          | Notes, events, emails, tasks and lead fields |

### What it can do

- Writes a brief on an account, contact or lead from Salesforce data.
- Suggests reasons to reach out, with the record behind each one.
- Drafts a first email, and saves it as a task after a yes.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                      | The agent answers                                                                               | Saved in Salesforce          |
| -------------------------------------------- | ----------------------------------------------------------------------------------------------- | ---------------------------- |
| Brief me on Example Labs                     | Company, people, deals, activity and what is missing. Says that nothing was checked on the web. | Nothing                      |
| Draft an email to Sam Sample                 | A short draft without internal details. Shall I save it?                                        | Nothing                      |
| Yes                                          | The draft is saved as a task. No email was sent.                                                | One open task with the draft |
| Research Qwxz Holdings _(not in Salesforce)_ | I found nothing with that name.                                                                 | Nothing                      |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Folder                  | Component                                                                | Purpose                                                                        |
| ----------------------- | ------------------------------------------------------------------------ | ------------------------------------------------------------------------------ |
| `aiAuthoringBundles/`   | `Prospect_Research`                                                      | Agent Script: a router, two working subagents and a scope guard                |
| `classes/`              | `PR_FindRecord`                                                          | Finds an account, contact or open lead by name, email address or Id            |
| `classes/`              | `PR_BuildBrief`                                                          | Returns the brief, the reasons, and the only facts an email may use            |
| `classes/`              | `PR_CheckDraft`                                                          | Checks a draft before the seller sees it                                       |
| `classes/`              | `PR_SaveDraft`                                                           | Checks the draft again and saves it as a task                                  |
| `classes/`              | `PR_OutreachReasons`                                                     | The reasons to reach out and their time limits. Change them here               |
| `classes/`              | `PR_OutreachRules`                                                       | The rules every draft must pass                                                |
| `classes/`              | `PR_BriefSelector`, `PR_PersonSelector`, `PR_BriefWriter`, `PR_TextUtil` | Read the records and write the brief                                           |
| `classes/`              | `PR_ResearchTest`, `PR_OutreachTest`, `PR_TestData`                      | Apex tests and their test data                                                 |
| `genAiPromptTemplates/` | `PR_OutreachDraft`                                                       | Writes and revises the email                                                   |
| `permissionsets/`       | `Prospect_Research_Access`                                               | Access to the four actions, the opt-out fields, and reading and creating tasks |

It uses standard objects only.

## How it protects prospects

- **Opt-outs are respected.** If a person has opted out of email, no draft is
  written. This is checked again when saving. If the seller cannot read the
  opt-out field, email is refused too.
- **Do Not Call is shown** in the brief, with the draft and on the saved task, and
  the draft does not suggest a phone call.
- **Support cases stay internal.** The seller sees open cases in the brief, but
  they are not given to the email prompt. A draft that contains the number or
  subject of an open case is refused. This does not catch a case described in
  other words, or a subject shorter than 12 characters, so read each draft.
- **Deal details stay internal.** Record facts given to the email prompt hold no
  deal names, stages or amounts, and a draft that contains the name of a deal is
  refused. Names shorter than 12 characters are not checked.
- **Reasons come from records, not from the AI model.** Apex works them out, and
  each one names the record and date behind it.
- **Saving needs a clear yes.** The script saves exactly the draft that was shown.
  See [Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).
- **It sees only what the seller can see.** A part the seller cannot read is
  reported as unreadable, not as empty.

## External Dependencies

- **Agentforce and Einstein** turned on, with prompt templates available.
- This is an **employee agent**. It runs as the signed-in user and needs no agent
  user or messaging channel.
- Sellers need their usual read access to accounts, contacts, leads,
  opportunities, cases and activities. The permission set does not add it.
- Sellers need access to run prompt templates, for example through the standard
  **Prompt Template User** permission set.

## Deploy

```bash
sf project deploy start -d agents/Prospect_Research -o <your-org-alias>
sf agent publish authoring-bundle --api-name Prospect_Research -o <your-org-alias>
sf agent activate --api-name Prospect_Research -o <your-org-alias>
```

Deploy to a sandbox, scratch or Developer Edition org first.

## Post-Deploy Configuration

1. **Permission set**: assign `Prospect_Research_Access` to each seller, and to
   admins who test the agent. In some orgs the email opt-out and Do Not Call
   fields are hidden even from admins, and then the agent refuses to draft.
2. **Agent access**: give those sellers access to the agent in Setup.
3. **Reasons**: the time limits are constants in `PR_OutreachReasons`, such as 60
   days without activity, or a deal lost 90 to 730 days ago.
4. **Email style**: edit `PR_OutreachDraft` to match your tone. The agent does not
   know what you sell, so its drafts do not describe it unless the seller adds it.
   You can put approved wording in the template. See
   [Prompt templates](../../docs/DESIGN-PATTERNS.md#prompt-templates) first.

## Limits

- It works on one record at a time and does not build prospect lists.
- Converted leads are not found. Use the contact instead.
- Contacts are linked to a company through their main account only.
- The brief lists up to 5 deals, activities and cases of each type, and 8 people,
  with the total. Emails and notes are not read.
- An account has no email address of its own, so an email needs a contact.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md) for the live test script.

```bash
sf apex run test --tests PR_ResearchTest --tests PR_OutreachTest --wait 10 --result-format human
```

## Owner

Salesforce Agent Library maintainers
