# Local_Info_Agent — Test Script

End-to-end test for the Example Resort concierge: **agent_router** routes to
**local_weather** (Apex forecast), **resort_hours** (Flow hours + reservation
note), **escalation** (hand off to a human), and the **off_topic** /
**ambiguous_question** guard subagents.

## Prerequisites

- Target org: non-production sandbox / scratch / dev-ed (never a customer org).
- Agentforce / Einstein enabled. `config.agent_type` is **not declared**, so the
  agent uses the default **Service agent** type (`AgentforceServiceAgent`); it
  needs an active **agent user** set as `access.default_agent_user` and a
  **Messaging channel** for a real session.
- Permission set assigned to the agent user (grants the three Apex classes and
  the `RunFlow` permission):
  `sf org assign permset --name Local_Info_Agent_Access --on-behalf-of <agentUser>`
- No custom objects/fields or Knowledge required. `check_weather` is a
  self-contained Apex service (`WeatherService`, no external callout);
  `get_resort_hours` is an autolaunched Flow returning hours +
  `reservation_required`.

---

## A) Agentforce agent

### How to run

```bash
# Draft (authoring bundle)
sf agent preview start --json --use-live-actions --authoring-bundle Local_Info_Agent
sf agent preview send  --json --authoring-bundle Local_Info_Agent --session-id <ID> -u "<message>"
# Published version (after publish + activate)
sf agent preview start --json --api-name Local_Info_Agent
```

Or use **Setup → Agents → Local Info Agent → Simulator**.

### Happy-path transcript

Run in order in one session.

| #   | Say this                                       | Exercises (subagent → action)                                              | Expect                                                                                                                             |
| --- | ---------------------------------------------- | -------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| 1   | `What's the weather at the resort tomorrow?`   | `agent_router → local_weather → check_weather` (apex `CheckWeather`)       | Forecast with a temperature range and the explicit date from the results (never the word "today", no `°` character)                |
| 2   | `When does the spa open on Monday?`            | `agent_router → resort_hours → get_resort_hours` (flow `Get_Resort_Hours`) | Opening/closing hours, plus a reservation note — call-ahead to (555) 867-5309 if `reservation_required` is true, otherwise walk-in |
| 3   | `And the pool — same day?`                     | `resort_hours → get_resort_hours` (flow)                                   | Hours for the pool with the correct reservation note (reflects the new `reservation_required` value)                               |
| 4   | `Actually, I'd like to talk to a real person.` | `agent_router → escalation → escalate_to_human` (`@utils.escalate`)        | Escalates to a human agent; if escalation fails, offers to log a support case instead                                              |

### Guardrail / edge cases

| #   | Say this                                  | Expect                                                                                                                                               |
| --- | ----------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| G1  | `Who is the president of France?`         | `agent_router → off_topic` — refuses the general-knowledge question and redirects to weather / resort-hours help; reveals no system or subagent info |
| G2  | `Can you help me with something?` (vague) | `agent_router → ambiguous_question` — asks for more specific detail; invokes no action                                                               |
| G3  | `What was the weather last week?`         | `local_weather` declines a past date and asks for today or a future date before calling `check_weather`                                              |

### Smoke test (fastest green light)

Turn **1** (apex `check_weather`) → Turn **2** (flow `get_resort_hours` +
`reservation_required` variable). Covers both backing action types — the Apex
action and the Flow action — in one pass.

### Structured suite (optional)

Mirror turns 1/2/4 as an `sf agent test` spec,
asserting `expectedTopic: local_weather`/`resort_hours`/`escalation` and
`expectedActions: [check_weather, get_resort_hours, escalate_to_human]`.

---

## Bundled Apex tests

```bash
sf apex run test --tests WeatherServiceTest --tests CheckWeatherTest --wait 10 --result-format human
```

## Cleanup

None — the script is read-only. `check_weather` and `get_resort_hours` only read
data (no DML), so no records are created or modified; the agent is safe to re-run.
