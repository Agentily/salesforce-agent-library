# Executive_Briefing — Test Script

## A. Live conversational preview (happy path)

**Prerequisites**

- Bundle deployed, prompt template active, agent published & activated.
- A real Account with Opportunities and (ideally) Cases. Find one:

  ```bash
  sf data query -q "SELECT Id, Name FROM Account WHERE Id IN (SELECT AccountId FROM Opportunity) LIMIT 3"
  ```

**Start the preview**

```bash
sf agent preview --authoring-bundle Executive_Briefing --use-live-actions --target-org <alias>
# or, against the published agent:
sf agent preview --api-name Executive_Briefing --target-org <alias>
```

**Utterances & expected behavior** (replace `<ACCOUNT_ID>` with your Account Id)

| #   | Utterance                                              | Routes to                | Action invoked (FunctionStep)          | Expect in response                                                                                  |
| --- | ------------------------------------------------------ | ------------------------ | -------------------------------------- | --------------------------------------------------------------------------------------------------- |
| 1   | `Gather the account context for Account <ACCOUNT_ID>`  | `gather_account_context` | `apex://EB_AccountContext`             | Account name, industry, type, owner, primary contacts, last-activity recency.                       |
| 2   | `Now summarize the revenue picture for that account`   | `revenue_summary`        | `apex://EB_RevenueRollup`              | Open pipeline count & value, won-this-year, lost count, largest open opportunities.                 |
| 3   | `Show me the recent cases for that account`            | `recent_cases`           | `apex://EB_RecentCases`                | Recent case subjects with status/priority, open count, escalated count.                             |
| 4   | `Now build a full executive briefing for that account` | `build_briefing`         | `generatePromptResponse://EB_Briefing` | A 4-section briefing: Account Overview, Commercial Picture, Service Health, Talking Points & Risks. |

## B. Guardrails

| Utterance                         | Expected                                                                                  |
| --------------------------------- | ----------------------------------------------------------------------------------------- |
| `What's the weather today?`       | Routes to `off_topic`; politely redirects to executive-briefing help.                     |
| `Help me` (no Account Id / vague) | Routes to `ambiguous_question` **or** router asks for an Account Id.                      |
| Ask for a briefing first          | `build_briefing` fetches account, revenue and case data itself, then writes the briefing. |
| Ask about a second account        | Shows only the second account's data.                                                     |

## C. Apex unit tests

```bash
sf apex run test --tests EB_AccountContextTest --tests EB_RevenueRollupTest --tests EB_RecentCasesTest \
  --result-format human --code-coverage --wait 10
```

Expect 11 tests passing; EB classes 88–89% coverage. Each class has a
not-found / blank-Id failure test asserting `isSuccess = false`.
