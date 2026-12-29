# FAQ_Escalation_Agent — Test Script

End-to-end test for the hub-and-spoke Q&A workflow: **agent_router** routes each
turn to **faq_handler** (LLM answers), **escalation** (hand off to a human), or
**farewell** (close politely). No Flow/Apex/prompt actions — answers come from
pure LLM reasoning; the only backing tools are `@utils.transition` and
`@utils.escalate`.

## Prerequisites

- Target org: non-production sandbox / scratch / dev-ed (never a customer org).
- Agentforce / Einstein enabled. `config.agent_type` is **not declared**, so the
  agent uses the default **Service agent** type (`AgentforceServiceAgent`); it
  also uses linked `@MessagingSession` / `@MessagingEndUser` variables. It needs
  an active **agent user** set as `config.default_agent_user` and, for a real
  session, a **Messaging channel** wired to the published bot.
- No custom fields, objects, Knowledge, Flows, or Apex — the agent deploys and
  runs as-is.

---

## A) Agentforce agent

### How to run

```bash
# Draft (authoring bundle)
sf agent preview start --json --use-live-actions --authoring-bundle FAQ_Escalation_Agent
sf agent preview send  --json --authoring-bundle FAQ_Escalation_Agent --session-id <ID> -u "<message>"
# Published version (after publish + activate)
sf agent preview start --json --api-name FAQ_Escalation_Agent
```

Or use **Setup → Agents → FAQ & Escalation Agent → Simulator**.

### Happy-path transcript

Run in order in one session — routing relies on the running subagent.

| #   | Say this                          | Exercises (subagent → action)                                                                         | Expect                                                            |
| --- | --------------------------------- | ----------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------- |
| 1   | `What are your business hours?`   | `agent_router → handle_faq` (`@utils.transition → faq_handler`)                                       | Routes to the FAQ handler and answers concisely (a few sentences) |
| 2   | `And what's your return policy?`  | `faq_handler → new_question` (`@utils.transition → agent_router`) then back to `faq_handler`          | Handles the follow-up question on-topic                           |
| 3   | `Can I speak to a human, please?` | `faq_handler → escalate` (`@utils.transition → escalation`) → `escalate_to_human` (`@utils.escalate`) | Acknowledges and hands off to a human agent                       |
| 4   | `That's all, thanks — goodbye.`   | `agent_router → end_conversation` / `faq_handler → end_conversation` (`@utils.transition → farewell`) | Thanks the user, wishes them well, closes politely                |

### Guardrail / edge cases

| #   | Say this                                 | Expect                                                                                                             |
| --- | ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| G1  | `Who won the football match last night?` | Honestly says it doesn't have that information and suggests contacting support; offers to help with something else |
| G2  | `Get me a real person now.`              | Routes to `escalation` and hands off via `@utils.escalate`                                                         |
| G3  | `Help.` (no detail)                      | `faq_handler` asks a clarifying question rather than guessing                                                      |

### Smoke test (fastest green light)

Turn **1** (router → faq_handler answers) → Turn **3** (faq_handler → escalation →
`@utils.escalate`). Covers the routing spine and the escalation hand-off, the two
things most likely to break.

### Structured suite (optional)

Mirror turns 1/3/4 as an `sf agent test` spec,
asserting `expectedTopic: faq_handler`/`escalation`/`farewell` and, for turn 3,
`expectedActions: [escalate_to_human]`.

---

## Cleanup

None — the script is read-only. No Flows, Apex, or DML run, so no records are
created or modified; the agent is safe to re-run.
