# Agent Spec: Opportunity_Strategy

## Purpose & Scope

An internal **account-executive** assistant that answers _"how do I win this
deal?"_ for one open Opportunity. Given an Opportunity Id it reads the deal
context, finds comparable won deals, produces a win strategy (with risks and
stakeholder gaps), recommends and optionally creates next-step Tasks, drafts a
follow-up email, and generates an executive summary. It operates only on
Salesforce CRM data (Opportunity, related activities, ClosedWon history).

## Behavioral Intent

- **Must know the Opportunity first.** Every strategic step requires an
  `opportunity_id`; if absent, the agent asks for it and does nothing else.
- **Ground before advising.** The win strategy, follow-up, and exec summary are
  generated from the _fetched_ deal context and comparable deals — never from
  the model's general knowledge. Analyze (and ideally find-similar) run before
  the strategy prompt.
- **Recommend, then act on confirmation.** It proposes next steps; it only
  creates Tasks when the user agrees (writes go through a Flow).
- **Backing logic:** 2 Apex reads, 3 Prompt Templates (Flex), 1 Flow write.
- **Guardrails:** `off_topic` (redirect non-sales requests) and
  `ambiguous_question` (ask to clarify). No live-agent escalation — this is an
  internal productivity tool, not a customer channel.
- **State persists across subagents:** the fetched deal context, the comparable
  deals, and the generated win strategy are stored so downstream subagents
  (follow-up, exec summary, next steps) reuse them without re-fetching.

## Subagent Map

```mermaid
%%{init: {'theme':'neutral'}}%%
graph TD
    R[start_agent<br/>agent_router]

    R -->|"analyze / summarize this deal"| A[analyze_opportunity<br/>Subagent]
    R -->|"how have we won deals like this?"| S[find_similar_won_deals<br/>Subagent]
    R -->|"what's missing / risks / gaps"| G[identify_gaps<br/>Subagent]
    R -->|"what should I do next"| C[recommend_actions<br/>Subagent]
    R -->|"draft a follow-up email"| D[draft_followup<br/>Subagent]
    R -->|"give me an exec summary"| E[exec_summary<br/>Subagent]
    R -->|out of scope| O[off_topic<br/>Subagent]
    R -->|unclear intent| Q[ambiguous_question<br/>Subagent]

    A -->|"apex OS_ReadOppContext<br/>set opp_context"| A
    S -->|"apex OS_SimilarDeals<br/>set similar_deals"| S
    G -->|"prompt OS_WinStrategy<br/>set win_strategy"| G
    C -->|"flow OS_CreateNextSteps"| C
    D -->|"prompt OS_FollowupEmail"| D
    E -->|"prompt OS_ExecSummary"| E
```

All transitions from the router are **handoffs**. The typical flow is a
pipeline: `analyze_opportunity` → `find_similar_won_deals` → `identify_gaps`
(strategy) → then any of `recommend_actions` / `draft_followup` / `exec_summary`.

## Variables

- `opportunity_id` (mutable string = "") — the target Opportunity Id. Set from
  user input (planner-extracted). Read by every action. Gates all strategic steps.
- `opp_context` (mutable string = "") — deal summary + recent activities/emails/
  events, from `OS_ReadOppContext`. Read by `OS_WinStrategy`, `OS_FollowupEmail`,
  `OS_ExecSummary`.
- `similar_deals` (mutable string = "") — summary of comparable ClosedWon deals,
  from `OS_SimilarDeals`. Read by `OS_WinStrategy`.
- `win_strategy` (mutable string = "") — generated strategy incl. risks,
  stakeholder gaps, and recommended next actions, from `OS_WinStrategy`. Read by
  `recommend_actions`, `draft_followup`, `exec_summary`.

> **Design note (lessons applied):** action I/O is kept to **primitive strings**
> so no `complex_data_type_name` is needed on any Apex/Flow output (avoids the
> `recordInfoType`/SObject-output pitfalls). Prompt templates use the
> `generatePromptResponse://` target, `"Input:"`-prefixed inputs, and the
> `promptResponse` output, captured via `set @variables.x = @outputs.promptResponse`.

## Actions & Backing Logic

### analyze_opportunity → `read_opp_context`

- **Target:** `apex://OS_ReadOppContext`
- **Inputs:** `opportunityId` (string, required) — from `@variables.opportunity_id`
- **Outputs (all strings, all visible):** `oppSummary` (name/stage/amount/close date/probability/account), `activitySummary` (recent tasks/events/emails rolled up), `isSuccess`, `errorMessage`
- Stub: SOQL the Opportunity + related `Task`/`Event`/`OpportunityContactRole`; format a compact text context. `set @variables.opp_context` from `oppSummary` + `activitySummary`.

### find_similar_won_deals → `find_similar_deals`

- **Target:** `apex://OS_SimilarDeals`
- **Inputs:** `opportunityId` (string, required)
- **Outputs (strings, visible):** `similarDealsSummary` (top N ClosedWon deals with similar Amount band / same Industry or Product, and what moved them), `matchCount`, `isSuccess`, `errorMessage`
- Stub: derive the current opp's profile (Amount range, Account Industry, primary product), SOQL `ClosedWon` opps matching it, summarize. `set @variables.similar_deals`.

### identify_gaps → `build_win_strategy`

- **Target:** `generatePromptResponse://OS_WinStrategy` (Prompt Template)
- **Inputs:** `"Input:oppContext"` (from `@variables.opp_context`), `"Input:similarDeals"` (from `@variables.similar_deals`)
- **Output:** `promptResponse` (string, visible) — win strategy, key risks, stakeholder gaps, and recommended next actions. `set @variables.win_strategy = @outputs.promptResponse`.

### recommend_actions → `create_next_steps`

- **Target:** `flow://OS_CreateNextSteps`
- **Inputs:** `opportunityId` (string), `nextSteps` (string — newline-separated actions, planner-filled from `win_strategy`)
- **Outputs:** `taskCount` (string), `isSuccess`, `errorMessage`
- Creates follow-up `Task` records on the Opportunity. **Only invoked after user confirms.**

### draft_followup → `draft_followup_email`

- **Target:** `generatePromptResponse://OS_FollowupEmail` (Prompt Template)
- **Inputs:** `"Input:oppContext"`, `"Input:winStrategy"`
- **Output:** `promptResponse` (string, visible) — a concise, professional follow-up email.

### exec_summary → `generate_exec_summary`

- **Target:** `generatePromptResponse://OS_ExecSummary` (Prompt Template)
- **Inputs:** `"Input:oppContext"`, `"Input:winStrategy"`
- **Output:** `promptResponse` (string, visible) — an executive-ready deal summary.

> Backing logic (all included): **Apex** `OS_ReadOppContext`,
> `OS_SimilarDeals` (+ tests); **Prompt Templates** `OS_WinStrategy`,
> `OS_FollowupEmail`, `OS_ExecSummary`; **Flow** `OS_CreateNextSteps`.
> `OS_FollowupEmail` is separate so the email has its own template instead of
> overloading `OS_WinStrategy`.

## Gating Logic

- All strategic actions **available when `@variables.opportunity_id != ""`** —
  nothing runs without a target deal.
- `build_win_strategy` expects `opp_context` populated (analyze first);
  `create_next_steps`, `draft_followup`, `exec_summary` expect `win_strategy`
  populated. Enforced via instructions + the pipeline ordering; the router still
  allows direct entry, in which case the subagent asks the user to analyze first.

## Architecture Pattern

**Hub-and-spoke** router → 6 domain subagents (used as a soft pipeline) + 2
guardrail subagents (`off_topic`, `ambiguous_question`). Shared state
(`opp_context`, `similar_deals`, `win_strategy`) lets late steps reuse earlier
work without re-querying.

## Agent Configuration

- **developer_name:** `Opportunity_Strategy`
- **agent_label:** `Opportunity Strategy`
- **agent_type:** `AgentforceEmployeeAgent` — internal AE productivity tool,
  runs as the logged-in user. **No `default_agent_user`; no MessagingSession
  linked variables** (Lead_Nurturing lesson).
- **Build location:** scaffold + iterate in a dev-org project
  (`force-app`), preview with `--use-live-actions`, then package into
  `agents/Opportunity_Strategy/` with README + `TEST-SCRIPT.md`.
- **Data needs:** standard Opportunity/Task/Event/OpportunityContactRole — no
  custom objects/fields required for v1.
