# Agent Spec: Forecast_Review

## Purpose & Scope

An internal **sales-manager** assistant that answers _"why did the forecast
move, and where's the risk?"_ Given a time window (default: current quarter) it
snapshots the open pipeline, computes period-over-period stage/amount deltas,
reviews rep activity, and produces an executive forecast-change report. Read-only
over standard Opportunity data — no writes.

## Behavioral Intent

- **Ground in live pipeline data** — every number comes from the Apex reads, not
  the model. The exec report is generated from the fetched snapshot + deltas.
- **Explain movement, don't just list deals** — the report attributes the change
  to specific stage slips, pushed close dates, new/lost deals.
- **Read-only** — no records created or updated (a manager review tool).
- **Guardrails:** `off_topic`, `ambiguous_question`.
- **State persists:** the snapshot and deltas are stored so the report prompt
  reuses them.

## Subagent Map

```mermaid
%%{init: {'theme':'neutral'}}%%
graph TD
    R[start_agent<br/>agent_router]
    R -->|"show the pipeline / snapshot"| A[analyze_pipeline<br/>Subagent]
    R -->|"what moved since last period"| S[detect_stage_movement<br/>Subagent]
    R -->|"how active are the reps"| V[rep_activity_review<br/>Subagent]
    R -->|"build the forecast report"| B[build_report<br/>Subagent]
    R -->|out of scope| O[off_topic]
    R -->|unclear| Q[ambiguous_question]
```

Pipeline: `analyze_pipeline` → `detect_stage_movement` (+ optional
`rep_activity_review`) → `build_report`.

## Variables

- `period` (mutable string = "") — time window label (e.g. "this quarter"); planner-filled.
- `pipeline_snapshot` (mutable string = "") — open pipeline by stage/amount, from `FR_PipelineSnapshot`.
- `stage_deltas` (mutable string = "") — period-over-period movement, from `FR_StageDeltas`.
- `activity_summary` (mutable string = "") — rep activity rollup, from `FR_RepActivity`.

## Actions & Backing Logic

### analyze_pipeline → `pipeline_snapshot` — `apex://FR_PipelineSnapshot`

- Inputs: `period` (string). Outputs: `snapshot` (string — open pipeline grouped by stage: count, amount, weighted amount), `isSuccess`, `errorMessage`. Sets `pipeline_snapshot`.

### detect_stage_movement → `stage_deltas` — `apex://FR_StageDeltas`

- Inputs: `period` (string). Outputs: `deltas` (string — from `OpportunityFieldHistory`: stage changes, amount changes, pushed close dates, new/won/lost in window), `isSuccess`, `errorMessage`. Sets `stage_deltas`.

### rep_activity_review → `rep_activity` — `apex://FR_RepActivity`

- Inputs: `period` (string). Outputs: `activitySummary` (string — Tasks/Events per owner on open opps), `isSuccess`, `errorMessage`. Sets `activity_summary`.

### build_report → `build_exec_report` — `generatePromptResponse://FR_ExecReport`

- Inputs: `"Input:snapshot"`, `"Input:deltas"`, `"Input:activity"` (from the three variables). Output: `promptResponse` — executive forecast-change report (headline movement, drivers, at-risk deals, recommended manager actions).

## Gating Logic

- `build_exec_report` expects `pipeline_snapshot` + `stage_deltas` populated;
  if empty, the subagent runs the analyses first (or asks). No writes → no
  destructive gating needed.

## Architecture Pattern

Hub-and-spoke → 3 read subagents + 1 report subagent + 2 guardrails; shared
state feeds the report prompt.

## Agent Configuration

- **developer_name:** `Forecast_Review` · **agent_label:** `Forecast Review`
- **agent_type:** `AgentforceEmployeeAgent` (internal manager tool; no agent user / messaging)
- **Data:** standard Opportunity + OpportunityFieldHistory + Task/Event. No custom objects.
