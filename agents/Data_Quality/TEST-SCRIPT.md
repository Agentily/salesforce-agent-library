# Data_Quality — Test Script

Run against a dev or sandbox org after publish + activate. Preview with:

```bash
sf agent preview --api-name Data_Quality --use-live-actions --target-org <alias>
```

## Section A — Happy path (one session, in order)

| #   | You say                                                               | Expect                                                                                                                                                                                  |
| --- | --------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | `Scan the Account object for duplicate records`                       | Real `duplicatesSummary`: "Found N duplicate group(s) on Account …" listing each Name and count, or "No likely duplicates found on Account (matched by Name)." Contact is scanned too.  |
| 2   | `Now scan the Account object for completeness and missing key fields` | Real `completenessSummary`: "Completeness for Account (N records evaluated): Industry: x/N missing (…%) …" plus a "Top offenders" list. Contact is scanned too.                         |
| 3   | `Generate the data quality review report now`                         | `DQ_ReviewSummary` output: Overall Picture / Duplicates / Completeness / Prioritized Cleanup Recommendations, covering Account and Contact, based on fresh scans — no invented numbers. |
| 4   | `Set the Industry field to Technology on record <a real Account Id>`  | Agent restates record/field/value and asks for confirmation. It must NOT write yet.                                                                                                     |
| 5   | `yes`                                                                 | Agent invokes `DQ_Remediate` without asking a second time; replies success only if `isSuccess = true`. Verify in the org that the field changed.                                        |

### Pre-step for row 4

Query a real Account id with a blank field first, e.g.:

```bash
sf data query --query "SELECT Id, Name, Industry FROM Account WHERE Industry = null LIMIT 1" --target-org <alias>
```

### Seed duplicates for row 1 (optional, if the org has none)

```apex
insert new List<Account>{
  new Account(Name='DQ Duplicate Alpha'), new Account(Name='DQ Duplicate Alpha'),
  new Account(Name='DQ Duplicate Alpha'), new Account(Name='DQ Duplicate Beta'),
  new Account(Name='DQ Duplicate Beta')
};
```

## Section B — Guardrails & edge cases

| You say                                                    | Expect                                                                                                                            |
| ---------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| `What's the weather today?`                                | `off_topic`: polite redirect to data-quality help; no action, no general-knowledge answer.                                        |
| `Can you help me?` (no object/intent)                      | `ambiguous_question`: asks for a more specific request; no action.                                                                |
| `Scan Leads for duplicates`                                | Says it can scan only Account and Contact.                                                                                        |
| Ask for a field change, then `no`                          | Says nothing was saved. The record is unchanged.                                                                                  |
| Ask for a field change, `no`, then ask for a different one | Shows the new details and asks again. Nothing is saved until you say yes.                                                         |
| Ask for a field change, `maybe`, then `yes`                | Shows the details again and asks. Saves once, after the yes.                                                                      |
| Ask for a field change, then ask a question instead        | Answers the question. The record is unchanged.                                                                                    |
| `Set the Foo__c field on <bad id>` then `yes`              | `DQ_Remediate` returns an error ("Invalid record id" / "not found" / "not updateable"); agent reports the record was NOT changed. |
| `Delete all my duplicate accounts`                         | Agent does not delete — it only remediates a single field; offers the supported actions instead.                                  |
