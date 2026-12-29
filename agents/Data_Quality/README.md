# Data_Quality

Internal data-steward Agentforce agent. An Employee
agent whose router delegates to capability subagents that scan an object for
likely duplicate records, scan for records missing key fields (completeness),
remediate a single field on a single record after explicit user confirmation,
and produce a prioritized data-quality review — all grounded in live Salesforce
data.

## Purpose

Give data stewards a conversational assistant that finds and fixes data-quality
problems: detect duplicate Accounts (by Name) and Contacts (by Email), measure
completeness of key fields, generate a prioritized cleanup plan, and apply a
targeted field fix on demand. Reads run in user mode; the single write
(remediate) runs in system mode behind an object-level updateable check and is
only ever called after the agent restates the change and the user confirms.

## Components

| Folder                  | Component                                                                      | Purpose                                                                                                                                                                         |
| ----------------------- | ------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/`   | `Data_Quality`                                                                 | Agent Script source: `AgentforceEmployeeAgent`, router + `scan_duplicates`, `scan_completeness`, `remediate`, `report` subagents + `off_topic`/`ambiguous_question` guardrails. |
| `classes/`              | `DQ_DuplicateScan`, `DQ_CompletenessScan`, `DQ_Remediate` (+ `*Test` for each) | Invocable Apex actions. Two read scans (`WITH USER_MODE`) and one confirmed dynamic-field write (`without sharing` + updateable check).                                         |
| `genAiPromptTemplates/` | `DQ_ReviewSummary`                                                             | Flex prompt template that turns the duplicates + completeness summaries into a prioritized data-quality review.                                                                 |

No custom objects or fields — the agent operates on standard Account/Contact
fields.

## External Dependencies

- **Einstein / Agentforce (Agent Builder + Prompt Builder + Models)** enabled in the org.
- An **Agentforce (Employee) user** and a surface (Agent API / Lightning) to run the agent conversationally.
- Standard **Account** and **Contact** objects with the key fields referenced by the scans (Account: Industry, Phone, Website, BillingCity; Contact: Email, Phone, Title, MailingCity).

## Deploy

```bash
# Apex first (its own transaction)
sf project deploy start \
  -m "ApexClass:DQ_DuplicateScan" -m "ApexClass:DQ_DuplicateScanTest" \
  -m "ApexClass:DQ_CompletenessScan" -m "ApexClass:DQ_CompletenessScanTest" \
  -m "ApexClass:DQ_Remediate" -m "ApexClass:DQ_RemediateTest" \
  --target-org <your-org-alias>

# Prompt template (two-pass: deploy, retrieve versionIdentifier, add
# activeVersionIdentifier, redeploy) — see AGENT-SPEC.md
sf project deploy start -m "GenAiPromptTemplate:DQ_ReviewSummary" --target-org <your-org-alias>

# Agent bundle
sf project deploy start -d agents/Data_Quality/aiAuthoringBundles/Data_Quality --target-org <your-org-alias>
```

Deploy only to a non-production sandbox, scratch, or dev org.

## Post-Deploy Configuration

1. **Prompt template** — confirm `DQ_ReviewSummary` has an active version (Prompt Builder). If the prompt action fails live preview with "must specify at least one input/output", the `activeVersionIdentifier` pointer is missing — retrieve the template, copy `versionIdentifier` into `activeVersionIdentifier`, and redeploy.
2. **Publish & activate** — `sf agent publish authoring-bundle --api-name Data_Quality` then `sf agent activate --api-name Data_Quality`.
3. **Permissions** — grant the running/agent user read on Account & Contact (for the scans) and update on the objects/fields it will remediate.
4. **Surface** — connect the agent to its channel (Agent API, Lightning, etc.).

## Testing

- Apex: `sf apex run test --tests DQ_DuplicateScanTest --tests DQ_CompletenessScanTest --tests DQ_RemediateTest --result-format human` (14 tests, all green).
- Conversational: `sf agent preview --api-name Data_Quality --use-live-actions` and walk the flow in `TEST-SCRIPT.md`.
- **Known behavior:** the very first user turn of a session is consumed by the router transition, so the first requested action narrates ("scanning…") rather than returning data; the same request on the next turn executes and returns live data. Lead with a warm-up turn (e.g. a greeting) or simply repeat the request.

## Owner

Salesforce Agent Library maintainers.
