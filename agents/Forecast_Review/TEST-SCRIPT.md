# Forecast_Review — Test Script

End-to-end test for the sales-manager forecast review: snapshot pipeline →
detect movement → review rep activity → build executive report. Read-only.

## Prerequisites

- Target org: non-production sandbox / scratch / dev-ed (never a customer org).
- Agentforce / Einstein enabled (Flex prompt template). **Employee agent** —
  runs as the logged-in user; no agent user or Messaging channel.
- The running user can execute the three `FR_` Apex classes.
- Some **open Opportunities** with CloseDate in the current quarter (across a
  couple of stages, with Amount) so the snapshot returns data. For richer
  movement output, enable Opportunity field-history tracking.

---

## A) Agentforce agent

### How to run

```bash
sf agent preview start --json --use-live-actions --authoring-bundle Forecast_Review
sf agent preview send  --json --authoring-bundle Forecast_Review --session-id <ID> -u "<message>"
# Published version (after publish + activate)
sf agent preview start --json --api-name Forecast_Review
```

Or use **Setup → Agents → Forecast Review → Simulator**.

### Happy-path transcript

Run in order in one session — the report fetches its own data, so turn 4 also works alone.

| #   | Say this                                          | Exercises (subagent → action)                                       | Expect                                                                                                              |
| --- | ------------------------------------------------- | ------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| 1   | `Snapshot the current pipeline for this quarter.` | `analyze_pipeline → pipeline_snapshot` (apex `FR_PipelineSnapshot`) | Open pipeline grouped by stage: count, total $, weighted $, plus a total line                                       |
| 2   | `What moved in the pipeline this period?`         | `detect_stage_movement → stage_deltas` (apex `FR_StageDeltas`)      | Stage/amount/close-date movement + won/lost counts; "no recorded movement" if field history is off (graceful)       |
| 3   | `Review rep activity on open deals this quarter.` | `rep_activity_review → rep_activity` (apex `FR_RepActivity`)        | Per-owner rollup (open opps, activity count) + count of inactive deals                                              |
| 4   | `Build the executive forecast-change report.`     | `build_report → build_exec_report` (**prompt** `FR_ExecReport`)     | Exec report: headline movement, drivers, at-risk deals, recommended manager actions — based on freshly fetched data |

### Guardrail / edge cases

| #   | Say this                                             | Expect                                         |
| --- | ---------------------------------------------------- | ---------------------------------------------- |
| G1  | `What's the weather in Amsterdam?`                   | Off-topic redirect back to forecast review     |
| G2  | `Tell me about the thing.`                           | Ambiguous — asks the user to be more specific  |
| G3  | (org with no open pipeline) `Snapshot the pipeline.` | "No open pipeline for this period." — no error |

### Smoke test (fastest green light)

Turns **1 → 4** — an Apex read plus the Flex **prompt template**, confirming the
report is based on the fetched data.

### Structured suite (optional)

Mirror turns 1/4 as an `sf agent test` spec,
asserting `expectedTopic: analyze_pipeline`/`build_report` and
`expectedActions: [pipeline_snapshot, build_exec_report]`.

---

## Bundled Apex tests

```bash
sf apex run test --tests FR_PipelineSnapshotTest --tests FR_StageDeltasTest --tests FR_RepActivityTest --wait 10 --result-format human
```

## Cleanup

None — the agent is **read-only** (no records created or updated). Safe to
re-run.
