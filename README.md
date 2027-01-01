# Salesforce Agent Library

Free, reusable Agentforce agents. Pick one, deploy its folder to your org, and
adapt it.

Each agent is a self-contained Salesforce DX package: the Agent Script source
plus every flow, Apex class, custom field, prompt template and permission set it
needs. Nothing in here is tied to a particular org or company.

## Agents

| Agent                                                            | For               | What it does                                                                                                                                                                                              |
| ---------------------------------------------------------------- | ----------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [Verification_Agent](agents/Verification_Agent/)                 | Customers         | Confirms who the customer is with an emailed one-time code before giving any help. A starting point for other service agents.                                                                             |
| [Case_Resolution_Agent](agents/Case_Resolution_Agent/)           | Customers         | Verifies the customer by email code, shows the status of their own cases, and hands over to a person when needed.                                                                                         |
| [Customer_Service_Agent](agents/Customer_Service_Agent/)         | Customers         | Classifies an issue, suggests an article, then creates or escalates a case. Article search returns sample data until you connect your own.                                                                |
| [Order_Management](agents/Order_Management/)                     | Customers         | Verifies the customer by email code, shows their own orders and delivery details, and sends a request to change or cancel an order once they confirm. A person decides on every request.                  |
| [Returns_Refunds](agents/Returns_Refunds/)                       | Customers         | Verifies the customer by email code, checks whether a product can be returned, opens a return request once they confirm, and shows its status. A person decides on every refund.                          |
| [Billing_Help](agents/Billing_Help/)                             | Customers         | Verifies the customer by email code, explains their own charges and balance, and opens a billing dispute once they confirm. Never takes payments or promises credits.                                     |
| [Appointment_Booking](agents/Appointment_Booking/)               | Customers         | Verifies the customer by email code, then books, moves and cancels their own appointments on one calendar once they confirm.                                                                              |
| [Cancellation_Retention](agents/Cancellation_Retention/)         | Customers         | Verifies the customer by email code, asks why they are leaving, may show one offer you approved, and logs their choice once they confirm.                                                                 |
| [Warranty_Registration](agents/Warranty_Registration/)           | Customers         | Verifies the customer by email code, registers products they bought, says whether their own products are under warranty, and opens a warranty claim once they confirm. A person decides on every claim.   |
| [Insurance_Claim_Intake](agents/Insurance_Claim_Intake/)         | Policyholders     | Verifies the policyholder by email code, takes the first report of a loss, opens the claim once they confirm, and lists the documents needed. Never says whether a loss is covered.                       |
| [Partner_Deal_Registration](agents/Partner_Deal_Registration/)   | Partners          | Verifies the partner by email code, registers a deal once they confirm, and shows the status of their own registrations. Says only whether the channel team needs to review a deal, never why.            |
| [Public_Service_Requests](agents/Public_Service_Requests/)       | Residents         | Takes reports such as potholes and missed bins once the resident confirms, and gives the status to someone with the reference and secret code. Puts danger to life first.                                 |
| [FAQ_Escalation_Agent](agents/FAQ_Escalation_Agent/)             | Customers         | Answers only from the approved answers you fill in, and hands over to a person when it has none.                                                                                                          |
| [Local_Info_Agent](agents/Local_Info_Agent/)                     | Customers         | Gives weather and opening hours for a fictional resort. Uses sample data; shows Apex and Flow actions together.                                                                                           |
| [Website_Lead_Concierge](agents/Website_Lead_Concierge/)         | Website visitors  | Answers questions from approved answers, takes contact details with consent, and books a meeting once the visitor confirms.                                                                               |
| [Lead_Nurturing](agents/Lead_Nurturing/)                         | Sales             | Qualifies leads, books meetings, drafts and sends approved follow-ups, and updates status and score.                                                                                                      |
| [Prospect_Research](agents/Prospect_Research/)                   | Sales             | Briefs a seller on an account, contact or lead from Salesforce data only, suggests reasons to reach out, and drafts a first email to save as a task. Never sends email.                                   |
| [Opportunity_Strategy](agents/Opportunity_Strategy/)             | Sales             | Reviews a deal, compares it with similar wins, and suggests a plan and next steps.                                                                                                                        |
| [Quote_Builder](agents/Quote_Builder/)                           | Sales             | Looks up list prices, prepares a quote for an open deal from your price book within your discount limit, and saves it as a draft once the seller confirms. Never sends it.                                |
| [Sales_Coach](agents/Sales_Coach/)                               | Sales             | Role-plays a sales call with a fictional buyer, gives feedback against your own playbook with quotes as evidence, and saves private practice sessions once the seller confirms. Not a performance review. |
| [Forecast_Review](agents/Forecast_Review/)                       | Sales managers    | Explains how the pipeline moved over a period and where the risk is. Read-only.                                                                                                                           |
| [Customer_Renewal](agents/Customer_Renewal/)                     | Account teams     | Finds contracts about to expire, checks account health, and creates a renewal opportunity once you confirm.                                                                                               |
| [Executive_Briefing](agents/Executive_Briefing/)                 | Executives        | Prepares a customer meeting brief from account, revenue and case data. Read-only.                                                                                                                         |
| [Collections_Assistant](agents/Collections_Assistant/)           | Finance staff     | Ranks overdue accounts, explains what an account owes, drafts polite reminders for a person to review, and logs and checks promises to pay. Never contacts a customer.                                    |
| [Data_Quality](agents/Data_Quality/)                             | Admins            | Finds duplicates and missing fields, and fixes one field at a time once you confirm.                                                                                                                      |
| [Case_Triage](agents/Case_Triage/)                               | Service teams     | Lists new cases, suggests a priority, type, reason and queue, flags possible duplicates, and saves once you confirm.                                                                                      |
| [Service_Rep_Assistant](agents/Service_Rep_Assistant/)           | Service reps      | Summarizes a case, suggests next steps, and drafts a reply for the rep to send. Saves internal notes once you confirm.                                                                                    |
| [Complaint_Handling](agents/Complaint_Handling/)                 | Service teams     | Logs complaints, tracks due dates from your own settings, and drafts acknowledgements and responses for a person to review. Never contacts a customer or decides a complaint.                             |
| [Proactive_Service_Outreach](agents/Proactive_Service_Outreach/) | Service teams     | Explains known issues, finds customers who may be affected and says why, and prepares updates from approved wording for review. Never sends anything.                                                     |
| [Admin_Assistant](agents/Admin_Assistant/)                       | Admins            | Explains what a user can access and why, finds custom fields that look unused, and lists users with powerful permissions. Read-only.                                                                      |
| [HR_Policy_Leave](agents/HR_Policy_Leave/)                       | Employees         | Answers HR policy questions only from the answers you approve, and logs leave requests for a manager to decide on.                                                                                        |
| [IT_Help_Desk](agents/IT_Help_Desk/)                             | Employees         | Troubleshoots common IT problems from approved steps, logs IT tickets and access requests after a clear yes, and shows employees their own tickets.                                                       |
| [Recruiting_Coordinator](agents/Recruiting_Coordinator/)         | HR and recruiting | Shows openings, applications and interviews, schedules interviews once you confirm, and drafts candidate replies and updates. Never judges candidates and never sends anything.                           |

**33 agents are available now.** How we choose new ones is in the
[roadmap](docs/USE-CASE-ROADMAP.md).

## What has been tested

As of January 2027, against a Developer Edition org:

- Every agent passed a check-only deployment, its Agent Script compiled, and all
  906 bundled Apex tests passed.
- Every agent was also tested in live conversations with real actions, including
  the prompt templates. The tests covered normal requests, off-topic questions
  and, for the agents that save after confirmation, saying yes, saying no and
  changing the subject.
- **Not confirmed:** that emails arrive. Ten agents verify customers with a code
  sent by email, and that email step was skipped in their live conversations. See
  [email settings](docs/DESIGN-PATTERNS.md#email).
- **Not tested:** publishing the agents and using them on a real channel, such as
  messaging.

AI replies vary. Run the agent's `TEST-SCRIPT.md` in a sandbox before you rely
on it. [Design patterns](docs/DESIGN-PATTERNS.md) explains how the agents are
built.

## Quick start

You need the [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli)
and an org with Agentforce turned on.

1. Get the code and sign in to a sandbox or Developer Edition org:

   ```bash
   git clone https://github.com/Agentily/salesforce-agent-library.git
   cd salesforce-agent-library
   sf org login web --alias my-sandbox
   ```

2. Read the agent's README. It shows what the agent can do, with examples of what
   you say and what it answers. It also lists what your org needs first, such as a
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
> `Verification_Agent`, `Case_Resolution_Agent`, `Returns_Refunds`,
> `Billing_Help`, `Appointment_Booking`, `Cancellation_Retention`,
> `Warranty_Registration`, `Insurance_Claim_Intake`, `Partner_Deal_Registration`
> and `Order_Management` include the same verification flows, so in one org they share a single copy, and changing it
> affects all of them. `Billing_Help` and `Collections_Assistant` share the same
> invoice objects.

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
