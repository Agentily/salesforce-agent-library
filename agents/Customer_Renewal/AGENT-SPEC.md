# Agent Spec: Customer_Renewal

## Purpose & Scope

An internal **customer-success / AE** assistant that manages upcoming renewals.
It finds expiring contracts, assesses account health (open cases + recent
activity + deal history), and on confirmation creates a renewal Opportunity,
drafts an executive renewal email, and produces a success plan.

## Behavioral Intent

- **Ground in the account's real signals** — health assessment and emails come
  from fetched Contract/Case/Opportunity data, not general knowledge.
- **Recommend, then act on confirmation** — the renewal Opportunity is only
  created after the user confirms (write goes through a Flow).
- **Guardrails:** `off_topic`, `ambiguous_question`.
- **State persists:** the selected account/contract, health summary, and support
  summary flow into the email + success-plan prompts.

## Subagent Map

```mermaid
%%{init: {'theme':'neutral'}}%%
graph TD
    R[start_agent<br/>agent_router]
    R -->|"which contracts are expiring"| F[find_expiring_contracts<br/>Subagent]
    R -->|"how healthy is this account"| H[assess_health<br/>Subagent]
    R -->|"review support history"| S[review_support_history<br/>Subagent]
    R -->|"create the renewal opp"| B[build_renewal_opp<br/>Subagent]
    R -->|"draft the renewal email"| D[draft_exec_email<br/>Subagent]
    R -->|"build a success plan"| P[success_plan<br/>Subagent]
    R -->|out of scope| O[off_topic]
    R -->|unclear| Q[ambiguous_question]
```

Pipeline: `find_expiring_contracts` → `assess_health` (+ `review_support_history`)
→ then `build_renewal_opp` / `draft_exec_email` / `success_plan`.

## Variables

- `account_id` (mutable string = "") — target Account; echoed/captured by health check.
- `days_ahead` (mutable string = "90") — how far ahead to look for contracts.
- `contracts_summary` (mutable string = "") — from `RN_ExpiringContracts`.
- `confirm_step` (mutable string = "") — locks saving until the user confirms.
- `health_summary` (mutable string = "") — from `RN_HealthScore`.
- `support_summary` (mutable string = "") — from `RN_SupportHistory`.

## Actions & Backing Logic

### find_expiring_contracts → `find_expiring` — `apex://RN_ExpiringContracts`

- Inputs: `daysAhead` (string, default "90"). Outputs: `contractsSummary` (string — Contracts with EndDate within window: account, value, end date), `matchCount`, `isSuccess`, `errorMessage`.

### assess_health → `health_score` — `apex://RN_HealthScore`

- Inputs: `accountId` (string). Outputs: `accountId` (echo), `healthSummary` (string — open/recent Cases, activity recency, won/lost history, a simple health band), `isSuccess`, `errorMessage`. Sets `account_id` + `health_summary`.

### review_support_history → `support_history` — `apex://RN_SupportHistory`

- Inputs: `accountId` (string). Outputs: `supportSummary` (string — recent Cases: subject, status, priority, escalations), `isSuccess`, `errorMessage`. Sets `support_summary`.

### build_renewal_opp → `create_renewal_opp` — `flow://RN_CreateRenewalOpp`

- Inputs: `accountId` (string), `contractId` (string), `renewalName` (string). Outputs: `opportunityId`, `isSuccess`, `errorMessage`. Creates a renewal Opportunity. **Only after user confirms.**

### draft_exec_email → `draft_exec_email` — `generatePromptResponse://RN_ExecEmail`

- Inputs: `"Input:healthSummary"`, `"Input:supportSummary"`. Output: `promptResponse` — executive renewal email.

### success_plan → `build_success_plan` — `generatePromptResponse://RN_SuccessPlan`

- Inputs: `"Input:healthSummary"`, `"Input:supportSummary"`. Output: `promptResponse` — a renewal success plan (risks, goals, milestones).

## Gating Logic

- The email and success plan fetch account health and support history themselves,
  so each step works on its own.
- `create_renewal_opp` (the only write) stays locked until the user confirms
  (see [Design patterns](../../docs/DESIGN-PATTERNS.md)).

## Architecture Pattern

Hub-and-spoke → 3 read subagents + 1 write subagent + 2 prompt subagents + 2
guardrails.

## Agent Configuration

- **developer_name:** `Customer_Renewal` · **agent_label:** `Customer Renewal`
- **agent_type:** `AgentforceEmployeeAgent` (internal CS/AE tool; no agent user / messaging)
- **Data:** standard Account / Contract / Case / Opportunity. No custom objects for v1.
