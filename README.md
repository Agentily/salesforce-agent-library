# Salesforce Agent Library

Free, reusable Agentforce agents. Pick one, deploy its folder to your org, and
adapt it.

Each agent is a self-contained Salesforce DX package: the Agent Script source
plus every flow, Apex class, custom field, prompt template and permission set it
needs. Nothing in here is tied to a particular org or company.

## Agents

| Agent                                                    | For            | What it does                                                                                                                               |
| -------------------------------------------------------- | -------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| [Verification_Agent](agents/Verification_Agent/)         | Customers      | Confirms who the customer is with an emailed one-time code before giving any help. A starting point for other service agents.              |
| [Case_Resolution_Agent](agents/Case_Resolution_Agent/)   | Customers      | Verifies the customer by email code, shows the status of their own cases, and hands over to a person when needed.                          |
| [Customer_Service_Agent](agents/Customer_Service_Agent/) | Customers      | Classifies an issue, suggests an article, then creates or escalates a case. Article search returns sample data until you connect your own. |
| [FAQ_Escalation_Agent](agents/FAQ_Escalation_Agent/)     | Customers      | Answers only from the approved answers you fill in, and hands over to a person when it has none.                                           |
| [Local_Info_Agent](agents/Local_Info_Agent/)             | Customers      | Gives weather and opening hours for a fictional resort. Uses sample data; shows Apex and Flow actions together.                            |
| [Lead_Nurturing](agents/Lead_Nurturing/)                 | Sales          | Qualifies leads, books meetings, drafts and sends approved follow-ups, and updates status and score.                                       |
| [Opportunity_Strategy](agents/Opportunity_Strategy/)     | Sales          | Reviews a deal, compares it with similar wins, and suggests a plan and next steps.                                                         |
| [Forecast_Review](agents/Forecast_Review/)               | Sales managers | Explains how the pipeline moved over a period and where the risk is. Read-only.                                                            |
| [Customer_Renewal](agents/Customer_Renewal/)             | Account teams  | Finds contracts about to expire, checks account health, and creates a renewal opportunity once you confirm.                                |
| [Executive_Briefing](agents/Executive_Briefing/)         | Executives     | Prepares a customer meeting brief from account, revenue and case data. Read-only.                                                          |
| [Data_Quality](agents/Data_Quality/)                     | Admins         | Finds duplicates and missing fields, and fixes one field at a time once you confirm.                                                       |

Next: the [top 20 use cases](docs/USE-CASE-ROADMAP.md) we plan to add.

## What has been tested

As of December 2026, against a Developer Edition org:

- Every agent passed a check-only deployment (nothing was saved), all 77 bundled Apex tests passed, and
  its Agent Script compiled.
- **Not yet tested:** full conversations, prompt responses and real email
  delivery. Run the agent's `TEST-SCRIPT.md` in a sandbox before you rely on it.

## Quick start

You need the [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli)
and an org with Agentforce turned on.

1. Get the code and sign in to a sandbox or Developer Edition org:

   ```bash
   git clone https://github.com/Agentily/salesforce-agent-library.git
   cd salesforce-agent-library
   sf org login web --alias my-sandbox
   ```

2. Read the agent's README. It lists what your org needs first, such as a
   messaging channel or an agent user.

3. For customer-facing agents, open the `.agent` file and replace
   `__AGENT_USER_PLACEHOLDER__` with the username of your org's agent user.

4. Deploy the agent:

   ```bash
   sf project deploy start -d agents/Verification_Agent -o my-sandbox
   ```

5. Follow **Post-Deploy Configuration** in its README, then work through
   `TEST-SCRIPT.md`.

> **Deploying more than one?** Some agents ship their own copy of a shared part.
> `Verification_Agent` and `Case_Resolution_Agent` both include the same
> verification flows, so in one org they share a single copy, and changing it affects both.

## Contributing

New agents and fixes are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md),
then run:

```bash
npm ci
npm run validate:library
npm run prettier:verify
```

Never include credentials, customer data, or real company or personal names.

## License

[Apache 2.0](LICENSE). Two agents are adapted from Salesforce samples; see
[NOTICE](NOTICE). This is an independent project, not affiliated with or
supported by Salesforce.
