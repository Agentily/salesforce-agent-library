# Forecast_Review

## Purpose

An internal **sales-manager** assistant that answers _"why did the forecast move,
and where's the risk?"_ It snapshots the open pipeline by stage, computes
period-over-period movement, reviews rep activity, and produces an executive
forecast-change report. **Read-only** — it creates
and updates nothing.

### What it can do

- Shows the open pipeline by stage.
- Explains what moved, and which deals have no activity.
- Writes a forecast report with suggested actions.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                | The agent answers                                                                                                                          | Saved in Salesforce |
| -------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ | ------------------- |
| Snapshot the pipeline for this quarter | For each stage, the number of deals, the total and the weighted total. Then one overall total.                                             | Nothing             |
| What moved this period?                | Changes in stage, amount and close date, and how many deals were won and lost. Without field history tracking, it shows only closed deals. | Nothing             |
| Build the forecast-change report       | What changed and why, the deals at risk, and actions for the manager.                                                                      | Nothing             |
| What's the weather in Amsterdam?       | I can only help with the forecast.                                                                                                         | Nothing             |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Folder                                 | Component(s)                                       | Purpose                                                                                     |
| -------------------------------------- | -------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Forecast_Review`   | Agent Script source (`.agent`) + `bundle-meta.xml` | Employee agent: router + 4 domain subagents + 2 guardrails                                  |
| `classes/FR_PipelineSnapshot` (+ Test) | Invocable Apex                                     | `pipeline_snapshot` — open pipeline grouped by stage (count/amount/weighted)                |
| `classes/FR_StageDeltas` (+ Test)      | Invocable Apex                                     | `stage_deltas` — period-over-period movement (OpportunityFieldHistory + closed-deal counts) |
| `classes/FR_RepActivity` (+ Test)      | Invocable Apex                                     | `rep_activity` — task/event rollup per owner on open deals                                  |
| `genAiPromptTemplates/FR_ExecReport`   | Prompt Template (Flex)                             | `build_exec_report` — executive forecast-change report                                      |

No custom objects or fields — standard Opportunity / OpportunityFieldHistory /
Task / Event only.

## External Dependencies

- **Agentforce / Einstein** enabled (Flex prompt template consumes Flex credits).
- Runs as the **logged-in user** (Employee agent) — no agent user or Messaging channel.
- For richest `stage_deltas` output, **Opportunity field-history tracking** on
  StageName / Amount / CloseDate should be enabled; without it the action
  degrades gracefully to the closed-deal summary.

## Deploy

```bash
sf project deploy start -d agents/Forecast_Review -o <your-org-alias>
sf agent publish authoring-bundle --api-name Forecast_Review -o <your-org-alias>
sf agent activate --api-name Forecast_Review -o <your-org-alias>
```

Deploy only to a non-production sandbox, scratch, or dev org.

## Post-Deploy Configuration

1. **Prompt template** — `FR_ExecReport` deploys Published with an active
   version; no manual activation needed.
2. **User access** — grant the running managers access to the three `FR_` Apex
   classes (a permission set, or admin for testing).
3. (Optional) Enable **Opportunity field-history tracking** for fuller movement
   detection.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md) for the end-to-end test script and the
bundled Apex tests.

```bash
sf apex run test --tests FR_PipelineSnapshotTest --tests FR_StageDeltasTest --tests FR_RepActivityTest --wait 10 --result-format human
```

## Owner

Salesforce Agent Library maintainers
