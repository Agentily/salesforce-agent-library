# Customer_Renewal

## Purpose

An internal **customer-success / AE** assistant that manages upcoming renewals.
It finds expiring contracts, assesses account health (open cases + activity +
deal history), reviews support history, and — on confirmation — creates a
renewal Opportunity, drafts an executive renewal email, and produces a success
plan.

### What it can do

- Finds contracts that end soon.
- Shows account health and support history.
- Drafts a renewal email and a success plan, and creates a renewal opportunity after a yes.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                   | The agent answers                                                                                                                             | Saved in Salesforce                |
| --------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------- |
| Which contracts expire in the next 90 days?               | The contracts, with the account and end date. If there are none, it says so.                                                                  | Nothing                            |
| Assess the renewal health of account 001…                 | Health band: Watch<br>Open cases: 2<br>Cases (last 180 days): 5<br>Last activity: 2026-12-18<br>Opportunities won: 3<br>Opportunities lost: 1 | Nothing                            |
| Create a renewal opportunity named "Example FY27 Renewal" | Repeats the account, the contract and the name. Shall I create it?                                                                            | Nothing                            |
| Yes                                                       | The renewal opportunity was created.                                                                                                          | One opportunity, stage Prospecting |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Folder                                  | Component(s)                                       | Purpose                                                          |
| --------------------------------------- | -------------------------------------------------- | ---------------------------------------------------------------- |
| `aiAuthoringBundles/Customer_Renewal`   | Agent Script source (`.agent`) + `bundle-meta.xml` | Employee agent: router + 6 domain subagents + 2 guardrails       |
| `classes/RN_ExpiringContracts` (+ Test) | Invocable Apex                                     | `find_expiring` — Contracts ending within a window               |
| `classes/RN_HealthScore` (+ Test)       | Invocable Apex                                     | `health_score` — account health from cases/activity/deal history |
| `classes/RN_SupportHistory` (+ Test)    | Invocable Apex                                     | `support_history` — recent support cases summary                 |
| `genAiPromptTemplates/RN_ExecEmail`     | Prompt Template (Flex)                             | `draft_exec_email` — executive renewal email                     |
| `genAiPromptTemplates/RN_SuccessPlan`   | Prompt Template (Flex)                             | `build_success_plan` — renewal success plan                      |
| `flows/RN_CreateRenewalOpp`             | Autolaunched Flow                                  | `create_renewal_opp` — creates the renewal Opportunity           |

No custom objects or fields — standard Account / Contract / Case / Opportunity.

## External Dependencies

- **Agentforce / Einstein** enabled (Flex prompt templates consume Flex credits).
- Runs as the **logged-in user** (Employee agent) — no agent user or Messaging channel.
- **Contracts** with populated `EndDate` for `find_expiring` to return results
  (it returns a friendly empty message otherwise).

## Deploy

```bash
sf project deploy start -d agents/Customer_Renewal -o <your-org-alias>
sf agent publish authoring-bundle --api-name Customer_Renewal -o <your-org-alias>
sf agent activate --api-name Customer_Renewal -o <your-org-alias>
```

Deploy only to a non-production sandbox, scratch, or dev org.

## Post-Deploy Configuration

1. **Prompt templates** — `RN_ExecEmail` and `RN_SuccessPlan` deploy Published
   with an active version; no manual activation needed.
2. **User access** — grant the running users access to the three `RN_` Apex
   classes and the `RN_CreateRenewalOpp` flow (a permission set, or admin for testing).

Saving needs a clear yes. How this works: [Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md) for the end-to-end test script and the
bundled Apex tests.

```bash
sf apex run test --tests RN_ExpiringContractsTest --tests RN_HealthScoreTest --tests RN_SupportHistoryTest --wait 10 --result-format human
```

## Owner

Salesforce Agent Library maintainers
