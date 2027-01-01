# Executive_Briefing

Internal Agentforce **Employee** agent that assembles an executive pre-meeting
briefing for a customer Account. A router delegates to read-only capability
subagents that gather the account context, summarize the commercial/revenue
picture, review recent service cases, and synthesize a concise executive
briefing with talking points and risks — all grounded in Salesforce data.

## Purpose

Give an executive or account leader a fast, conversational way to walk into a
customer meeting prepared. Supply an Account Id and the agent will: read the
account overview (industry, type, owner, primary contacts, activity recency),
roll up the opportunity pipeline (open value, won-this-year, lost, largest open
deals), review recent Cases (open/escalated counts, recent subjects), and
generate a structured pre-meeting briefing. The agent is **read-only** — it
performs no writes.

### What it can do

- Describes an account: industry, owner, main contacts and last activity.
- Adds up open, won and lost deals, and reviews recent cases.
- Writes a briefing with talking points and risks.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                             | The agent answers                                                                                      | Saved in Salesforce |
| ----------------------------------- | ------------------------------------------------------------------------------------------------------ | ------------------- |
| Gather the context for account 001… | Name, industry, type, owner, main contacts and last activity.                                          | Nothing             |
| Summarize its revenue               | The number and value of open deals, what was won this year, what was lost, and the largest open deals. | Nothing             |
| Build a full briefing               | Four parts: Account Overview, Commercial Picture, Service Health, and Talking Points & Risks.          | Nothing             |
| Help me                             | Please give me the Id of the account you want a briefing on.                                           | Nothing             |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Folder                  | Component                                                             | Purpose                                                                                                                                                                |
| ----------------------- | --------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/`   | `Executive_Briefing`                                                  | Agent Script source: router + `gather_account_context`, `revenue_summary`, `recent_cases`, `build_briefing` subagents + `off_topic` / `ambiguous_question` guardrails. |
| `classes/`              | `EB_AccountContext`, `EB_RevenueRollup`, `EB_RecentCases` (+ `*Test`) | Invocable read-only Apex actions (all SOQL `WITH USER_MODE`), each with a unit test (>75% coverage).                                                                   |
| `genAiPromptTemplates/` | `EB_Briefing`                                                         | Flex prompt template that synthesizes the executive briefing from account, revenue, and cases inputs.                                                                  |

### Subagents & actions

| Subagent                 | Action              | Target                                 | Sets variable(s)                       |
| ------------------------ | ------------------- | -------------------------------------- | -------------------------------------- |
| `gather_account_context` | `gather_context`    | `apex://EB_AccountContext`             | `account_id`, `account_summary`        |
| `revenue_summary`        | `summarize_revenue` | `apex://EB_RevenueRollup`              | `revenue_summary`                      |
| `recent_cases`           | `review_cases`      | `apex://EB_RecentCases`                | `cases_summary`                        |
| `build_briefing`         | `generate_briefing` | `generatePromptResponse://EB_Briefing` | — (presents `promptResponse` directly) |

All action inputs/outputs are primitive strings. Each Apex action echoes/uses
the `accountId`, returns `isSuccess` + `errorMessage`, and returns a
not-found failure (rather than throwing) when the Account does not exist.

## External Dependencies

- **Einstein / Agentforce (Agent Builder + Prompt Builder + Models)** enabled in the org.
- Standard **Account**, **Opportunity**, **OpportunityContactRole**, **Contact**, and **Case** objects. No custom objects or fields.
- An **Agentforce user** and a channel to run the agent conversationally (not packaged — see Post-Deploy Configuration).

### Not in v1 (future roadmap)

The following were intentionally **excluded from v1** to keep the agent
read-only and dependency-free; they are candidate enhancements:

- **External news / market signals** — enrich the briefing with recent public news about the account via an external News API (requires a Named Credential + callout action).
- **PDF export** — render the briefing as a branded PDF for offline / email distribution.
- **Slack delivery** — post the briefing to a Slack channel or DM ahead of the meeting.

## Deploy

```bash
sf project deploy start -d agents/Executive_Briefing --target-org <your-org-alias>
```

Deploy only to a non-production sandbox, scratch, dev, or demo org.

> **Prompt template note:** see [Prompt templates](../../docs/DESIGN-PATTERNS.md#prompt-templates)
> if the briefing fails with a model error or an edit does not take effect.

## Post-Deploy Configuration

1. **Prompt template** — confirm a version of `EB_Briefing` is active in Prompt Builder.
2. **Publish & activate** — `sf agent publish authoring-bundle --api-name Executive_Briefing` then `sf agent activate --api-name Executive_Briefing`.
3. **Agent user & channel** — assign the agent to an active Agentforce user and connect a channel to surface it.
4. **Data access** — ensure the running user can read Account, Opportunity, OpportunityContactRole, Contact, and Case (actions run `WITH USER_MODE`).

## Testing

- **Apex unit tests:** `sf apex run test --tests EB_AccountContextTest --tests EB_RevenueRollupTest --tests EB_RecentCasesTest` — 12 tests, all passing; EB classes at 88–89% coverage.
- **Conversational preview:** `sf agent preview --api-name Executive_Briefing --target-org <alias>` (or `--authoring-bundle Executive_Briefing --use-live-actions`). See `TEST-SCRIPT.md` for a full walkthrough.

## Owner

Salesforce Agent Library maintainers.
