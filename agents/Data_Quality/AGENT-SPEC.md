# Data_Quality — Agent Spec

- **Type:** `AgentforceEmployeeAgent` (internal). No `default_agent_user`; no messaging-session linked variables.
- **Domain:** Operations. Internal data-steward assistant.
- **API version:** 66.0 across all Apex, prompt, and bundle metadata.

## Topology

```
agent_router (start)
├── scan_duplicates      → apex://DQ_DuplicateScan
├── scan_completeness    → apex://DQ_CompletenessScan
├── remediate            → apex://DQ_Remediate            (WRITE — confirmation-gated)
├── report               → generatePromptResponse://DQ_ReviewSummary
├── off_topic            (guardrail)
└── ambiguous_question   (guardrail)
```

## Variables (all `mutable string = ""`)

| Variable                                     | Set by                                                 | Used by  |
| -------------------------------------------- | ------------------------------------------------------ | -------- |
| `contact_duplicates`, `contact_completeness` | the same scans, run for Contact                        | `report` |
| `review_text`                                | `build_review`                                         | `report` |
| `confirm_step`                               | confirmation steps in `remediate`                      | saving   |
| `duplicates_summary`                         | `scan_duplicates` (`= @outputs.duplicatesSummary`)     | `report` |
| `completeness_summary`                       | `scan_completeness` (`= @outputs.completenessSummary`) | `report` |

## Actions (all I/O primitive strings)

| Action              | Target                                      | Inputs                                                                                                   | Outputs                                                        |
| ------------------- | ------------------------------------------- | -------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- |
| `scan_duplicates`   | `apex://DQ_DuplicateScan`                   | `objectName`                                                                                             | `duplicatesSummary`, `matchCount`, `isSuccess`, `errorMessage` |
| `scan_completeness` | `apex://DQ_CompletenessScan`                | `objectName`                                                                                             | `completenessSummary`, `isSuccess`, `errorMessage`             |
| `remediate`         | `apex://DQ_Remediate`                       | `recordId`, `fieldName`, `newValue`                                                                      | `isSuccess`, `errorMessage`                                    |
| `report`            | `generatePromptResponse://DQ_ReviewSummary` | `"Input:duplicates"`, `"Input:contactDuplicates"`, `"Input:completeness"`, `"Input:contactCompleteness"` | `promptResponse`                                               |

- Planner-filled inputs are captured with `...` in the tool binding.
- The script runs the scans for Account and Contact itself; `report` passes all four results into the prompt.

## Apex design

- **`DQ_DuplicateScan`** (`with sharing`) — aggregate SOQL `GROUP BY … HAVING COUNT(Id) > 1` on the match field (Account→Name, Contact→Email), `Database.query(q, AccessLevel.USER_MODE)`. Returns the duplicate groups + counts and the group count. Unsupported object → `isSuccess=false`.
- **`DQ_CompletenessScan`** (`with sharing`) — reads up to 2000 records `WITH USER_MODE`, computes % missing per key field and the top-10 offenders (records missing the most fields). Account and Contact supported.
- **`DQ_Remediate`** (`without sharing`) — resolves the SObjectType from the id, gates on `DescribeSObjectResult.isUpdateable()` (object-level), case-insensitively resolves the field, checks the field is updateable, coerces the text value to the field's type, and `update`s. Returns success/error. This is the only write and the agent must confirm with the user before calling it.
- Every Request and Result field on all three classes is `@InvocableVariable`-annotated (label + description). Each class has a `*Test` (15 methods total, all passing, >75% coverage).

## Prompt template

`DQ_ReviewSummary` (`einstein_gpt__flex`, Global, Published) — four string inputs (duplicates and completeness, for Account and Contact); emits a review with Overall Picture / Duplicates / Completeness / Prioritized Cleanup Recommendations, grounded strictly in the inputs. Deployed with the two-pass recipe (deploy without version identifiers → retrieve `versionIdentifier` → set `activeVersionIdentifier` → redeploy).

## Guardrails

- `off_topic` and `ambiguous_question` are the standard house guardrail subagents (no `escalation` subagent).
- Remediation is locked by the script until the user confirms (see [Design patterns](../../docs/DESIGN-PATTERNS.md)), and the agent never claims success unless the action returned `isSuccess = true`.
