# FAQ_Escalation_Agent

## Purpose

A reusable, self-contained FAQ agent that answers common customer questions
using pure LLM reasoning and hands off gracefully to a human agent when the
user asks to escalate. It uses a hub-and-spoke pattern — a router subagent
directs questions to an FAQ handler, with a dedicated escalation
subagents — and needs **no external Flows, Apex, or custom fields**, so it
deploys as-is and is a clean starting point for any knowledge/Q&A agent.

### What it can do

- Answers questions from the answers you approve.
- Says so when it has no approved answer.
- Hands over to a person.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                        | The agent answers                                                         | Saved in Salesforce                          |
| ---------------------------------------------- | ------------------------------------------------------------------------- | -------------------------------------------- |
| What are your business hours?                  | We are open Monday to Friday, 9:00 to 17:00. _(your own approved answer)_ | Nothing                                      |
| Do you ship to islands? _(no approved answer)_ | I don't have that information. Would you like to talk to a person?        | Nothing                                      |
| Can I speak to a person?                       | I'll transfer you now.                                                    | Nothing. The conversation goes to your queue |
| Who won the match last night?                  | I don't have that information. Can I help with something else?            | Nothing                                      |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Folder                                    | Component(s)                                                           | Purpose                                                                                                            |
| ----------------------------------------- | ---------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| `aiAuthoringBundles/FAQ_Escalation_Agent` | Agent Script source (`FAQ_Escalation_Agent.agent`) + `bundle-meta.xml` | Agent definition and source of truth. A router (`agent_router`) and two subagents: `faq_handler` and `escalation`. |

The agent uses only built-in utilities (`@utils.transition`, `@utils.escalate`)
and the three standard linked Messaging variables (`EndUserId`, `RoutableId`,
`ContactId`) plus three mutable session variables. There are no `flow://` or
`apex://` action targets, so no `flows/`, `classes/`, `objects/`, or
`permissionsets/` folders are required.

> `sf agent publish` creates the compiled `bots/` and `genAiPlannerBundles/` in
> your org. They are org-specific, so this library does not ship them.

## External Dependencies

These org prerequisites are **not** in this package and must exist in the
target org before the agent will run:

- **Agent user** — an active Salesforce user set as `default_agent_user`
  (see Post-Deploy Configuration).
- **Messaging channel** — a Messaging for In-App and Web (or equivalent)
  channel wired to the deployed bot so the linked `@MessagingSession` /
  `@MessagingEndUser` variables resolve at runtime.
- **Einstein / Agentforce licenses** enabled in the org.

## Deploy

```bash
sf project deploy start -d agents/FAQ_Escalation_Agent --target-org <your-org-alias>
sf agent publish authoring-bundle --api-name FAQ_Escalation_Agent --target-org <your-org-alias>
```

The first command deploys the authoring bundle; the second compiles and
publishes it (generating the planner bundle and bot). Deploy only to a
non-production sandbox, scratch, or dev org.

## Post-Deploy Configuration

> **Add your answers first.** The agent answers only from the approved answers in
> its `faq_handler` subagent. Replace every `[BRACKETED]` value there. Until you
> do, it says it doesn't have the information and offers a person.

1. **Set the agent user** — edit `access.default_agent_user` in
   `FAQ_Escalation_Agent.agent` to a real active user in the target org
   (the template ships the placeholder `__AGENT_USER_PLACEHOLDER__`), then
   re-publish.
2. **Wire the Messaging channel** — connect the published bot to a Messaging
   channel so sessions route to the agent.
3. **Activate** the agent/bot version.
4. **Tune the FAQ content** — the `faq_handler` topic list (business hours,
   returns, shipping, products, billing) is generic; replace it with your
   organisation's actual FAQ subjects.

## Testing

No test spec ships yet. To verify manually after publish:

1. Preview locally:
   `sf agent preview --api-name FAQ_Escalation_Agent --target-org <alias>`
2. Ask a common question (e.g. "What are your business hours?") → expect a
   concise, on-topic answer from `faq_handler`.
3. Ask something out of scope → expect an honest "I don't have that" plus a
   suggestion to contact support.
4. Say "I want to talk to a human" → expect a graceful hand-off via the
   `escalation` subagent (`@utils.escalate`).
5. Say goodbye → expect a polite close.

A structured `AiEvaluationDefinition` test suite is a welcome contribution.

## Owner

Salesforce Agent Library maintainers
