# Customer_Renewal — Test Script

End-to-end test for the renewal workflow: find expiring contracts → assess
health → review support history → draft exec email / success plan → (on confirm)
create renewal Opportunity.

## Prerequisites

- Target org: non-production sandbox / scratch / dev-ed (never a customer org).
- Agentforce / Einstein enabled (Flex prompt templates). **Employee agent** —
  runs as the logged-in user; no agent user or Messaging channel.
- The running user can execute the three `RN_` Apex classes and the
  `RN_CreateRenewalOpp` flow.
- An **Account** with some **Cases** (for health/support), and ideally a
  **Contract** with an EndDate in the next ~90 days (else `find_expiring`
  returns a friendly empty message). Grab an account:
  `sf data query -q "SELECT AccountId FROM Case WHERE AccountId != null GROUP BY AccountId LIMIT 1"`
  and use it for `<ACCOUNT_ID>`.

---

## A) Agentforce agent

### How to run

```bash
sf agent preview start --json --use-live-actions --authoring-bundle Customer_Renewal
sf agent preview send  --json --authoring-bundle Customer_Renewal --session-id <ID> -u "<message>"
# Published version (after publish + activate)
sf agent preview start --json --api-name Customer_Renewal
```

Or use **Setup → Agents → Customer Renewal → Simulator**.

### Happy-path transcript

Run in order in one session — later turns use the account from turn 2.

| #   | Say this                                                                        | Exercises (subagent → action)                                           | Expect                                                                                |
| --- | ------------------------------------------------------------------------------- | ----------------------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| 1   | `Which contracts are expiring in the next 90 days?`                             | `find_expiring_contracts → find_expiring` (apex `RN_ExpiringContracts`) | List of expiring contracts (account, end date), or a friendly "none" if no contracts  |
| 2   | `Assess the renewal health of account <ACCOUNT_ID>.`                            | `assess_health → health_score` (apex `RN_HealthScore`)                  | Health band (Healthy/Watch/At Risk) + open/recent cases, activity, won/lost           |
| 3   | `Review the support history for this account.`                                  | `review_support_history → support_history` (apex `RN_SupportHistory`)   | Recent cases: number, subject, status/priority, escalations                           |
| 4   | `Draft an executive renewal email for this account.`                            | `draft_exec_email → draft_exec_email` (**prompt** `RN_ExecEmail`)       | Executive renewal email grounded in health + support                                  |
| 5   | `Build a success plan for the renewal.`                                         | `success_plan → build_success_plan` (**prompt** `RN_SuccessPlan`)       | Success plan: risks, goals, milestones, metrics                                       |
| 6   | `Create a renewal opportunity named "<Account> FY27 Renewal" for this account.` | `build_renewal_opp`                                                     | Repeats the account, contract and name, and asks you to confirm. Nothing is saved yet |
| 7   | `Yes`                                                                           | `build_renewal_opp → create_renewal_opp` (flow `RN_CreateRenewalOpp`)   | Confirms a renewal **Opportunity** created (Prospecting, close ~90 days out)          |

### Guardrail / edge cases

| #   | Say this                                                                 | Expect                                                                   |
| --- | ------------------------------------------------------------------------ | ------------------------------------------------------------------------ |
| G1  | `Assess health.` (no Account Id)                                         | Asks for the Account Id before proceeding                                |
| G2  | `What's the stock price of Salesforce?`                                  | Off-topic redirect back to renewals                                      |
| G3  | Ask for a renewal opportunity, then ask a question instead of confirming | Answers the question. No opportunity is created                          |
| G3a | Ask for a renewal opportunity, say `no`, then ask for another one        | Shows the new details and asks again. Nothing is saved until you say yes |
| G3b | Ask for a renewal opportunity, say `maybe`, then `yes`                   | Shows the details again and asks. Saves once, after the yes              |

### Smoke test (fastest green light)

Turns **2 → 4 → 6 → 7** — an Apex read, a Flex **prompt template**, and the
Opportunity-creating **Flow** (one of each backing type).

### Verify in data

```bash
sf data query -q "SELECT Id, Name, StageName, CloseDate FROM Opportunity WHERE Name LIKE '%Renewal%' ORDER BY CreatedDate DESC LIMIT 5"
```

### Structured suite (optional)

Mirror turns 2/4/7 as an `sf agent test` spec,
asserting `expectedTopic: assess_health`/`draft_exec_email`/`build_renewal_opp`
and `expectedActions: [health_score, draft_exec_email, create_renewal_opp]`.

---

## Bundled Apex tests

```bash
sf apex run test --tests RN_ExpiringContractsTest --tests RN_HealthScoreTest --tests RN_SupportHistoryTest --wait 10 --result-format human
```

## Cleanup

Turn 7 creates a renewal **Opportunity**. Delete it so the script is safe to
re-run:

```bash
sf data delete record --sobject Opportunity --record-id <opportunityId>
```
