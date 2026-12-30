# Executive_Briefing — Agent Spec

- **API name:** `Executive_Briefing` · **Prefix:** `EB_` · **Type:** `AgentforceEmployeeAgent` (internal)
- **Mode:** read-only (no writes) · **apiVersion:** 66.0

## Goal

Assemble an executive pre-meeting briefing for a customer Account: account
context, commercial/revenue picture, recent service cases, and a synthesized
briefing with talking points and risks. Every statement grounded in fetched
Salesforce data; an Account Id is required before any data step.

## Conversation shape

`agent_router` → routes by intent to:

- `gather_account_context` → `apex://EB_AccountContext`
- `revenue_summary` → `apex://EB_RevenueRollup`
- `recent_cases` → `apex://EB_RecentCases`
- `build_briefing` → `generatePromptResponse://EB_Briefing` (the script fetches all three summaries first)
- `off_topic`, `ambiguous_question` (standard guardrails)

## Variables (all mutable string, default `""`)

| Variable          | Set by                  | Description                                                            |
| ----------------- | ----------------------- | ---------------------------------------------------------------------- |
| `account_id`      | `gather_context` (echo) | Target Account Id.                                                     |
| `account_summary` | `gather_context`        | Account overview: name/industry/type/owner, primary contacts, recency. |
| `revenue_summary` | `summarize_revenue`     | Open pipeline count/$, won-this-year, lost count, largest open opps.   |
| `cases_summary`   | `review_cases`          | Recent cases (subject/status/priority), open count, escalated count.   |

## Actions I/O (all primitive strings)

| Action              | Target                                 | Input                                           | Outputs                                                    |
| ------------------- | -------------------------------------- | ----------------------------------------------- | ---------------------------------------------------------- |
| `gather_context`    | `apex://EB_AccountContext`             | `accountId`                                     | `accountId`, `accountSummary`, `isSuccess`, `errorMessage` |
| `summarize_revenue` | `apex://EB_RevenueRollup`              | `accountId`                                     | `revenueSummary`, `isSuccess`, `errorMessage`              |
| `review_cases`      | `apex://EB_RecentCases`                | `accountId`                                     | `casesSummary`, `isSuccess`, `errorMessage`                |
| `generate_briefing` | `generatePromptResponse://EB_Briefing` | `Input:account`, `Input:revenue`, `Input:cases` | `promptResponse`                                           |

## Data model touched (read-only)

Account, Opportunity, OpportunityContactRole, Contact, Case — all standard;
all SOQL runs `WITH USER_MODE`. Not-found Account → `isSuccess = false` +
`errorMessage` (no exception thrown).

## Prompt template `EB_Briefing`

Flex template (`einstein_gpt__flex`, Global). Inputs `account`, `revenue`,
`cases` (all `primitive://String`). Produces a 4-section briefing: Account
Overview, Commercial Picture, Service Health, Talking Points & Risks.

## v1 exclusions (future)

External news API enrichment, PDF export, Slack delivery. See README →
External Dependencies.
