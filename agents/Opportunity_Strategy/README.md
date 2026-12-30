# Opportunity_Strategy

## Purpose

An internal **account-executive** assistant that answers _"how do I win this
deal?"_ for one open Opportunity. Given an Opportunity Id it reads the deal
context, finds comparable won deals, builds a win strategy (with risks and
stakeholder gaps), recommends and optionally creates next-step Tasks, drafts a
follow-up email, and produces an executive summary. It uses
standard CRM objects only.

## Components

| Folder                                    | Component(s)                                       | Purpose                                                                                     |
| ----------------------------------------- | -------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Opportunity_Strategy` | Agent Script source (`.agent`) + `bundle-meta.xml` | Employee agent: router + 6 domain subagents + 2 guardrails                                  |
| `classes/OS_ReadOppContext` (+ Test)      | Invocable Apex                                     | `read_opp_context` action — Opportunity + activities + contact roles → compact deal context |
| `classes/OS_SimilarDeals` (+ Test)        | Invocable Apex                                     | `find_similar_deals` action — comparable ClosedWon deals (amount band / industry)           |
| `genAiPromptTemplates/OS_WinStrategy`     | Prompt Template (Flex)                             | `build_win_strategy` — strategy, risks, stakeholder gaps, next actions                      |
| `genAiPromptTemplates/OS_FollowupEmail`   | Prompt Template (Flex)                             | `draft_followup_email` — follow-up email draft                                              |
| `genAiPromptTemplates/OS_ExecSummary`     | Prompt Template (Flex)                             | `generate_exec_summary` — executive summary                                                 |
| `flows/OS_CreateNextSteps`                | Autolaunched Flow                                  | `create_next_steps` — creates a follow-up Task on the Opportunity                           |

No custom objects or fields — v1 uses standard Opportunity / Task / Event /
OpportunityContactRole only.

## External Dependencies

- **Agentforce / Einstein** enabled (Flex prompt templates consume Flex credits).
- **Einstein Agent** capability for Employee agents. Runs as the **logged-in
  user** — no dedicated agent user or Messaging channel required.
- Standard Sales objects populated with some **ClosedWon** Opportunities for
  `find_similar_deals` to return comparables.

## Deploy

```bash
sf project deploy start -d agents/Opportunity_Strategy -o <your-org-alias>
sf agent publish authoring-bundle --api-name Opportunity_Strategy -o <your-org-alias>
sf agent activate --api-name Opportunity_Strategy -o <your-org-alias>
```

Deploy only to a non-production sandbox, scratch, or dev org.

## Post-Deploy Configuration

1. **Prompt templates** — the three `OS_*` templates deploy as **Published with
   an active version**; no manual activation needed. (If you author new prompt
   templates via metadata, note the 2-pass version-identifier dance.)
2. **User access** — assign the running AE users a permission set granting
   access to the three `OS_` Apex classes and the `OS_CreateNextSteps` flow, or
   run as an admin for testing.
3. No agent user / channel wiring required (Employee agent).

Saving needs a clear yes. How this works: [Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md) for the end-to-end test script
(happy-path transcript, guardrail cases, and the bundled Apex tests).

```bash
sf apex run test --tests OS_ReadOppContextTest --tests OS_SimilarDealsTest --wait 10 --result-format human
```

## Owner

Salesforce Agent Library maintainers
