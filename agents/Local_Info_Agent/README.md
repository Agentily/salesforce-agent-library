# Local_Info_Agent

> **Source & License.** Adapted from Salesforce's
> [forcedotcom/afdx-pro-code-testdrive](https://github.com/forcedotcom/afdx-pro-code-testdrive)
> (Coral Cloud Resort sample), © Salesforce, Inc., licensed under
> **Apache-2.0**. Reused under that license; original copyright and license
> notices are retained. Modified: renamed
> to a neutral example resort, agent instructions rewritten, sample data
> labelled, date and event features removed, tests added.

## Purpose

A next-gen (Agent Script) agent for the fictional Example Resort that gives
guests local weather forecasts and resort-facility hours, and escalates to a
human on request. Its real value to this library is as a **reference for all
three action types in one agent** — an Invocable Apex action (`check_weather`),
a Flow action (`get_resort_hours`), plus routing, mutable variables, and guard
subagents (off-topic / ambiguous). It complements `Verification_Agent`
(flows-only) and `FAQ_Escalation_Agent` (no actions).

### What it can do

- Gives the weather at a fictional resort, from sample data.
- Gives the opening hours of the spa, pool, gym and restaurant.
- Hands over to a person.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                           | The agent answers                                                             | Saved in Salesforce |
| --------------------------------- | ----------------------------------------------------------------------------- | ------------------- |
| What's the weather on 12 January? | The lowest and highest temperature for 12 January 2027.                       | Nothing             |
| When does the spa open on Monday? | The spa is open from 9:00 AM to 7:00 PM. Please book ahead at (555) 867-5309. | Nothing             |
| And the pool?                     | The pool is open from 6:00 AM to 10:00 PM. You don't need to book.            | Nothing             |
| Who is the president of France?   | I can only help with the weather and resort opening hours.                    | Nothing             |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Folder                                            | Component(s)                                       | Purpose                                                                                                                        |
| ------------------------------------------------- | -------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| `aiAuthoringBundles/Local_Info_Agent`             | Agent Script source (`.agent`) + `bundle-meta.xml` | Agent definition. Subagents: `agent_router`, `local_weather`, `resort_hours`, `escalation`, `off_topic`, `ambiguous_question`. |
| `classes/CheckWeather`                            | Invocable Apex                                     | `check_weather` action target (`apex://CheckWeather`); returns a forecast.                                                     |
| `classes/WeatherService` (+ `WeatherServiceTest`) | Apex service + test                                | Weather logic used by `CheckWeather`.                                                                                          |
| `flows/Get_Resort_Hours`                          | Autolaunched Flow                                  | `get_resort_hours` action target (`flow://Get_Resort_Hours`); returns facility hours + `reservation_required`.                 |
| `permissionsets/Local_Info_Agent_Access`          | Permission set                                     | Grants Apex class access (CheckWeather, WeatherService) and the `RunFlow` permission.                                          |

No custom objects or fields are required — the weather service is self-contained
(no external callout) and the flow uses standard data.

> `sf agent publish` creates the compiled `bots/` and `genAiPlannerBundles/` in
> your org. They are org-specific, so this library does not ship them.

## External Dependencies

- **Agent user** — an active user set as `access.default_agent_user`
  (ships with the placeholder `__AGENT_USER_PLACEHOLDER__`).
- **Messaging channel** — a Messaging channel wired to the published bot for
  runtime sessions.
- **Einstein / Agentforce licenses** enabled in the org (the permission set
  uses the `Einstein Agent` license).

## Deploy

```bash
sf project deploy start -d agents/Local_Info_Agent --target-org <your-org-alias>
sf agent publish authoring-bundle --api-name Local_Info_Agent --target-org <your-org-alias>
```

Deploy only to a non-production sandbox, scratch, or dev org.

## Post-Deploy Configuration

> **Sample data.** `WeatherService` always returns the same temperatures and
> `Get_Resort_Hours` has fixed hours. Replace both before going live.

1. **Set the agent user** — replace `__AGENT_USER_PLACEHOLDER__` in
   `Local_Info_Agent.agent` with a real active user, then re-publish.
2. **Assign the permission set** — `sf org assign permset -n Local_Info_Agent_Access`
   to the agent user (and any test users).
3. **Wire the Messaging channel** to the published bot and activate the agent.
4. **Adapt the domain** — the agent is themed for "Example Resort"; edit the
   system instructions, subagent copy, and the `WeatherService`/`Get_Resort_Hours`
   logic to your own use case.

## Testing

Existing Apex tests (`WeatherServiceTest`, `CheckWeatherTest`) run with:

```bash
sf apex run test --tests WeatherServiceTest --tests CheckWeatherTest --target-org <alias> --wait 10
```

Manual verification after publish:

1. `sf agent preview --api-name Local_Info_Agent --target-org <alias>`
2. "What's the weather at the resort tomorrow?" → forecast with a temperature
   range and an explicit date (from `check_weather`).
3. "When does the spa open on Monday?" → hours + reservation note (from
   `get_resort_hours`).
4. "Talk to a human" → graceful escalation.
5. Off-topic / vague prompt → redirected by the guard subagents.

A structured `AiEvaluationDefinition` test suite is a welcome contribution.

## Owner

Salesforce Agent Library maintainers
