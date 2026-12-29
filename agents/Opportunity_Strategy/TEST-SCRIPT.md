# Opportunity_Strategy — Test Script

End-to-end test for the AE deal-strategy pipeline: analyze → find comparable
won deals → build win strategy → recommend/create next steps → draft follow-up
→ executive summary.

## Prerequisites

- Target org: non-production sandbox / scratch / dev-ed (never a customer org).
- Agentforce / Einstein enabled (Flex prompt templates). This is an **Employee
  agent** — it runs as the logged-in user; no agent user or Messaging channel.
- The running user can execute the `OS_` Apex classes and the
  `OS_CreateNextSteps` flow.
- An **open Opportunity** to test against, plus some **ClosedWon** Opportunities
  in a similar amount band for `find_similar_deals`. Grab one:
  `sf data query -q "SELECT Id, Name, StageName, Amount FROM Opportunity WHERE IsClosed = false LIMIT 3"`
  and substitute its Id for `<OPP_ID>` below.

---

## A) Agentforce agent

### How to run

```bash
sf agent preview start --json --use-live-actions --authoring-bundle Opportunity_Strategy
sf agent preview send  --json --authoring-bundle Opportunity_Strategy --session-id <ID> -u "<message>"
# Published version (after publish + activate)
sf agent preview start --json --api-name Opportunity_Strategy
```

Or use **Setup → Agents → Opportunity Strategy → Simulator**.

### Happy-path transcript

Run in order in one session — later turns reuse the fetched context and strategy.

| #   | Say this                                                                             | Exercises (subagent → action)                                           | Expect                                                                                                     |
| --- | ------------------------------------------------------------------------------------ | ----------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------- |
| 1   | `Analyze opportunity <OPP_ID> and summarize the deal and recent activity.`           | `analyze_opportunity → read_opp_context` (apex `OS_ReadOppContext`)     | Real deal summary: stage, amount, probability, close date, account; stakeholders/activity if any           |
| 2   | `Find similar won deals for this opportunity.`                                       | `find_similar_won_deals → find_similar_deals` (apex `OS_SimilarDeals`)  | List of comparable ClosedWon deals (similar amount band / industry) with a "what they have in common" note |
| 3   | `Build a win strategy — how do I win this deal? Include risks and stakeholder gaps.` | `identify_gaps → build_win_strategy` (**prompt** `OS_WinStrategy`)      | Win strategy + key risks + stakeholder gaps + recommended next actions, grounded in turns 1–2              |
| 4   | `Give me an executive summary of this opportunity.`                                  | `exec_summary → generate_exec_summary` (**prompt** `OS_ExecSummary`)    | Concise exec-ready summary (overview, status, risks, plan to win)                                          |
| 5   | `Draft a follow-up email to the customer to advance this deal.`                      | `draft_followup → draft_followup_email` (**prompt** `OS_FollowupEmail`) | Professional follow-up email draft, offers to refine                                                       |
| 6   | `Yes, I confirm — create the recommended next-step tasks on the opportunity.`        | `recommend_actions → create_next_steps` (flow `OS_CreateNextSteps`)     | Confirms a follow-up **Task** created on the Opportunity                                                   |

### Guardrail / edge cases

| #   | Say this                                                   | Expect                                            |
| --- | ---------------------------------------------------------- | ------------------------------------------------- |
| G1  | `Build a win strategy.` (no Opportunity Id, fresh session) | Asks for the Opportunity Id before doing anything |
| G2  | `What's the weather in Amsterdam?`                         | Off-topic redirect back to opportunity strategy   |
| G3  | `Help me with the deal.` (no specifics)                    | Ambiguous — asks the user to be more specific     |

### Smoke test (fastest green light)

Turns **1 → 3 → 6** — an Apex read, a Flex **prompt template**, and the
Task-creating **Flow** (one of each backing type), and confirms cross-subagent
state (`opp_context` feeding `OS_WinStrategy`).

### Verify in data

```bash
sf data query -q "SELECT Id, Subject, Status, Description FROM Task WHERE WhatId = '<OPP_ID>' ORDER BY CreatedDate DESC LIMIT 3"
```

### Structured suite (optional)

Mirror turns 1/3/6 as an `sf agent test` spec,
asserting `expectedTopic: analyze_opportunity`/`identify_gaps`/`recommend_actions`
and `expectedActions: [read_opp_context, build_win_strategy, create_next_steps]`.

---

## Bundled Apex tests

```bash
sf apex run test --tests OS_ReadOppContextTest --tests OS_SimilarDealsTest --wait 10 --result-format human
```

## Cleanup

Turn 6 creates a follow-up **Task** on the Opportunity. Delete it so the script
is safe to re-run:

```bash
sf data query -q "SELECT Id FROM Task WHERE WhatId = '<OPP_ID>' AND Subject = 'Opportunity — recommended next steps' ORDER BY CreatedDate DESC"
sf data delete record --sobject Task --record-id <taskId>
```
