# Customer_Service_Agent

> **Source & License.** Adapted from Salesforce's
> [trailheadapps/agent-script-recipes](https://github.com/trailheadapps/agent-script-recipes)
> (`force-app-service/customerServiceAgent`), © Salesforce, Inc., licensed under
> **Apache-2.0**. Reused under that license; original copyright and license
> notices are retained. Modified: the
> customer, case and escalation flows now use real records instead of sample
> values, and the agent script was extended.

## Purpose

An end-to-end customer service agent (Agent Script) that classifies an incoming
issue, fetches the customer record, searches a knowledge base, and then either
creates or escalates a support case. It is the library's reference for a
**realistic multi-action service workflow** combining Invocable Apex, several
Flows, custom fields, and action chaining.

### What it can do

- Works out what kind of issue the customer has.
- Looks for an article that helps.
- Creates a case, or escalates one.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                     | The agent answers                                                                                              | Saved in Salesforce                    |
| ------------------------------------------- | -------------------------------------------------------------------------------------------------------------- | -------------------------------------- |
| My internet keeps disconnecting             | Treats it as a technical issue and looks for an article. If none fits, it says so and offers to create a case. | Nothing                                |
| Please create a case for this               | I've created a case. Your case number is 00001234.                                                             | One case                               |
| This is urgent, I've been down for two days | I've escalated your case.                                                                                      | The case is escalated, with the reason |
| What's the best pizza place near me?        | I can't help with that. I can help with a service issue.                                                       | Nothing                                |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Folder                                              | Component(s)                                       | Purpose                                                                                       |
| --------------------------------------------------- | -------------------------------------------------- | --------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Customer_Service_Agent`         | Agent Script source (`.agent`) + `bundle-meta.xml` | Agent definition (`developer_name: Customer_Service_Agent`) with router + service subagents.  |
| `classes/IssueClassifier` (+ `IssueClassifierTest`) | Invocable Apex + test                              | `classify_issue` action target (`apex://IssueClassifier`).                                    |
| `classes/CustomerServiceAgentFlowTest`              | Apex test                                          | Coverage for the four flows below.                                                            |
| `flows/FetchCustomer`                               | Autolaunched Flow                                  | `fetch_customer` action — finds a Contact by `Customer_ID__c`; returns only the loyalty tier. |
| `flows/SearchKnowledgeBase`                         | Autolaunched Flow                                  | `search_knowledge_base` action — **sample data only**, see below.                             |
| `flows/CreateCase`                                  | Autolaunched Flow                                  | `create_case` action — creates a support Case.                                                |
| `flows/EscalateCase`                                | Autolaunched Flow                                  | `escalate_case` action — escalates a Case.                                                    |
| `objects/Contact/fields`                            | `Customer_ID__c`, `Loyalty_Tier__c`                | Custom Contact fields the flows read/write.                                                   |
| `objects/Case/fields`                               | `Escalation_Reason__c`                             | Custom Case field the escalation flow sets.                                                   |
| `permissionsets/Customer_Service_Agent_Data`        | Permission set                                     | Case create/edit, Contact read, the three custom fields, `IssueClassifier` and flow access.   |

## External Dependencies

- **Agent user** — an active user set as `access.default_agent_user`
  (ships with the placeholder `__AGENT_USER_PLACEHOLDER__`).
- **Messaging channel** — wired to the published bot for runtime sessions.
- **Einstein / Agentforce licenses** enabled in the org.
- **Knowledge** — `SearchKnowledgeBase` returns one built-in sample article.
  Replace it with a search of your own Knowledge articles before going live.
- **Identity** — this agent does not verify who the customer is, so it never
  shares personal data. For account-specific help, use `Case_Resolution_Agent`.

## Deploy

```bash
sf project deploy start -d agents/Customer_Service_Agent --target-org <your-org-alias>
sf agent publish authoring-bundle --api-name Customer_Service_Agent --target-org <your-org-alias>
```

Deploy only to a non-production sandbox, scratch, or dev org.

## Post-Deploy Configuration

1. **Set the agent user** — replace `__AGENT_USER_PLACEHOLDER__` in
   `Customer_Service_Agent.agent` with a real active user, then re-publish.
2. **Assign the permission set** —
   `sf org assign permset -n Customer_Service_Agent_Data` to the agent user.
3. **Wire the Messaging channel** to the published bot and activate the agent.
4. **Replace `SearchKnowledgeBase`** with a search of your own Knowledge articles.

## Testing

Bundled Apex tests:

```bash
sf apex run test --tests IssueClassifierTest --tests CustomerServiceAgentFlowTest --target-org <alias> --wait 10
```

Manual verification after publish:

1. `sf agent preview --api-name Customer_Service_Agent --target-org <alias>`
2. Describe a problem → the agent classifies it, fetches the customer, and
   searches the knowledge base.
3. Confirm case creation → a Case is created (`create_case`).
4. Ask to escalate → the Case is escalated with an `Escalation_Reason__c`.

A structured `AiEvaluationDefinition` test suite is a welcome contribution.

## Owner

Salesforce Agent Library maintainers
