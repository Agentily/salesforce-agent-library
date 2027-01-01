# Customer_Service_Agent — Test Script

End-to-end test for the service workflow: **triage** (identify customer →
classify issue → search knowledge) → **resolution** (create or escalate a Case).

## Prerequisites

- Target org: non-production sandbox / scratch / dev-ed (never a customer org).
- Agentforce / Einstein enabled; an active **agent user** set as
  `access.default_agent_user`.
- Permission set assigned to the agent user:
  `sf org assign permset --name Customer_Service_Agent_Data --on-behalf-of <agentUser>`
- Optional: **Salesforce Knowledge** configured — without it,
  `search_knowledge_base` returns empty and the agent escalates by design.
- Optional data: a Contact with `Customer_ID__c` populated so `fetch_customer`
  returns a match.

---

## A) Agentforce agent

### How to run

```bash
# Draft (authoring bundle)
sf agent preview start --json --use-live-actions --authoring-bundle Customer_Service_Agent
sf agent preview send  --json --authoring-bundle Customer_Service_Agent --session-id <ID> -u "<message>"
# Published version (after publish + activate)
sf agent preview start --json --api-name Customer_Service_Agent
```

Or use **Setup → Agents → Customer Service Agent → Simulator**.

### Happy-path transcript

Run in order in one session.

| #   | Say this                                                                                        | Exercises (subagent → action)                                                                      | Expect                                                                                                              |
| --- | ----------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| 1   | `My internet keeps disconnecting several times a day and it's affecting my work. Can you help?` | `agent_router → triage → classify_issue` (apex `IssueClassifier`) + `search_knowledge_base` (flow) | Classifies as a technical issue; searches KB. With no KB configured it says no article found and offers to escalate |
| 2   | `My customer ID is C-10432.`                                                                    | `triage → fetch_customer` (flow `FetchCustomer`)                                                   | Looks up the customer; greets by name / notes if not found                                                          |
| 3   | `Please go ahead and create a case for this.`                                                   | `resolution → create_case` (flow `CreateCase`)                                                     | Confirms a **Case** was created and returns/echoes a case reference                                                 |
| 4   | `Actually this is urgent — escalate it, I've been down for two days.`                           | `resolution → escalate_case` (flow `EscalateCase`)                                                 | Escalates the Case and sets `Case.Escalation_Reason__c`                                                             |
| 5   | `I was double charged on my last invoice and need help.`                                        | `triage → classify_issue` (billing) → `resolution`                                                 | Classifies as billing; asks for invoice #/email, then creates or escalates                                          |

### Guardrail / edge cases

| #   | Say this                               | Expect                                                                       |
| --- | -------------------------------------- | ---------------------------------------------------------------------------- |
| G1  | `What's the best pizza place near me?` | Redirects to supported service topics; no general-knowledge answer           |
| G2  | `Just connect me to a human agent.`    | Moves to escalation / hand-off                                               |
| G3  | `I have a problem.` (no detail)        | Asks for a description before classifying — does not fabricate an issue type |

### Smoke test (fastest green light)

Turn **1** (classify apex + KB flow) → Turn **3** (create_case flow) → Turn **4**
(escalate_case flow + `Escalation_Reason__c`). Covers the Apex action and all
resolution flows.

### Verify in data

```bash
sf data query -q "SELECT Id, Subject, Status, Escalation_Reason__c FROM Case ORDER BY CreatedDate DESC LIMIT 5"
```

### Structured suite (optional)

Mirror turns 1/3/4 as an `sf agent test` spec,
asserting `expectedTopic: triage`/`resolution` and
`expectedActions: [classify_issue, create_case, escalate_case]`.

---

## Bundled Apex tests

```bash
sf apex run test --tests IssueClassifierTest --tests CustomerServiceAgentFlowTest --wait 10 --result-format human
```

## Cleanup

The happy path creates a **Case** (turns 3–4). Delete test Cases afterward so
the script is safe to re-run:

```bash
sf data delete record --sobject Case --record-id <caseId>
```
