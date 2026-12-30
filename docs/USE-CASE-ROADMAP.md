# Use-case roadmap: 20 agents

Ranked in December 2026. Eight of the 20 are now in the library:

- 1: [Case_Triage](../agents/Case_Triage/)
- 2: [Service_Rep_Assistant](../agents/Service_Rep_Assistant/)
- 3: [Admin_Assistant](../agents/Admin_Assistant/)
- 4: [Returns_Refunds](../agents/Returns_Refunds/)
- 5: [Billing_Help](../agents/Billing_Help/)
- 7: [HR_Policy_Leave](../agents/HR_Policy_Leave/)
- 10: [Appointment_Booking](../agents/Appointment_Booking/)
- 15: [Cancellation_Retention](../agents/Cancellation_Retention/)

## How they are ranked

Each use case is scored 1 to 5 on three things, and the scores are added:

- **Demand**: how often the need appears in published surveys and vendor material.
- **Gap**: how few ready-made options appear to exist.
- **Fit**: how much works in a free Developer Edition org, without extra licences.

The scores are our judgement, informed by the evidence below. They are not
survey results. No source we found ranks individual agent use cases by return.

## Evidence

- **Service is the largest market.** Agent use in customer service rose from 39%
  in 2025 to 66% in 2026. Named uses include proactive outreach, case resolution
  and case routing ([State of Service: AI Agents Edition][service], 3,075
  service professionals).
- **Sales wants prospecting help.** 54% of sellers have used agents, and 92% of
  those say agents help with prospecting. Rep onboarding and quoting are also
  named ([State of Sales 2026][sales], 4,050 sales professionals).
- **Narrow scope pays off.** Agent adopters credit clean data and a tightly
  bounded use case for their results ([Agentic AI survey][roi], 2,025
  decision-makers).
- **Most service teams still miss their target.** Only 4% of service leaders say
  AI has delivered the return they expected ([Gartner][gartner], 275 leaders).
- **The marketplace leans towards sales.** In late 2025, sales had 47 of 114
  AgentExchange listings. Customer service and commerce had 4 each and IT admin
  had 1 ([third-party analysis][exchange]; this is over a year old).
- **HR and IT are common internal starting points**, according to
  [consultant guides][internal]. This evidence is weaker than the surveys.

## The top 20

| #   | Use case                        | Who uses it   | What it does                                                                  | Demand | Gap | Fit | Total |
| --- | ------------------------------- | ------------- | ----------------------------------------------------------------------------- | ------ | --- | --- | ----- |
| 1   | Case Triage & Routing           | Service teams | Classifies new cases, sets priority, finds duplicates, routes with a reason   | 5      | 4   | 5   | 14    |
| 2   | Service Rep Assistant           | Service reps  | Summarizes the case, suggests next steps, drafts the reply                    | 5      | 4   | 5   | 14    |
| 3   | Salesforce Admin Assistant      | Admins        | Explains user access, finds unused fields and risky permissions; read-only    | 4      | 5   | 5   | 14    |
| 4   | Returns & Refunds               | Customers     | Checks eligibility, opens the return, gives refund status                     | 5      | 4   | 4   | 13    |
| 5   | Billing & Invoice Help          | Customers     | Explains charges, shows balances, opens disputes                              | 5      | 4   | 4   | 13    |
| 6   | IT Help Desk                    | Employees     | Troubleshoots, logs tickets, handles access requests                          | 5      | 4   | 4   | 13    |
| 7   | HR Policy & Leave               | Employees     | Answers policy questions from approved documents, logs requests               | 4      | 4   | 5   | 13    |
| 8   | Prospect Research               | Sellers       | Builds an account and contact brief, drafts first outreach                    | 5      | 2   | 5   | 12    |
| 9   | Website Lead Concierge          | Site visitors | Answers questions, qualifies, books a meeting                                 | 5      | 3   | 4   | 12    |
| 10  | Appointment Booking             | Customers     | Books, moves and cancels appointments                                         | 4      | 4   | 4   | 12    |
| 11  | Collections Assistant           | Finance       | Prioritizes overdue accounts, drafts reminders, logs promises to pay          | 4      | 4   | 4   | 12    |
| 12  | Proactive Service Outreach      | Service teams | Finds customers affected by an issue, drafts approved updates                 | 5      | 4   | 3   | 12    |
| 13  | Complaint Handling              | Service teams | Logs complaints, tracks deadlines, drafts responses for review                | 3      | 4   | 5   | 12    |
| 14  | Recruiting Coordinator          | HR            | Answers candidates, schedules interviews, drafts updates; never scores people | 4      | 4   | 4   | 12    |
| 15  | Cancellation & Retention        | Customers     | Finds the reason, offers approved options, processes the choice               | 4      | 4   | 4   | 12    |
| 16  | Sales Coach                     | Sellers       | Role-plays calls, scores against your playbook, supports onboarding           | 4      | 3   | 5   | 12    |
| 17  | Warranty & Product Registration | Customers     | Registers products, checks cover, opens claims                                | 3      | 4   | 4   | 11    |
| 18  | Insurance Claim Intake          | Policyholders | Collects first notice of loss, lists documents, opens the claim               | 4      | 3   | 4   | 11    |
| 19  | Partner Deal Registration       | Partners      | Checks conflicts, registers the deal, reports status                          | 3      | 4   | 4   | 11    |
| 20  | Public Service Requests         | Residents     | Takes requests, checks required details, gives status                         | 3      | 4   | 4   | 11    |

Ties are listed in the order we would build them.

## Build order

1. **First four: 1, 2, 3 and 7 (built).** They need only standard objects or a document
   library, so anyone can try them in a free org.
2. **Customer self-service set: 4, 5, 10 and 15 (built).** They reuse the
   verification gate from `Verification_Agent`.
3. **Next: 6, 8, 9 and 11**, followed by the rest as demand shows.

**Order Management** and **Quote Builder** were already planned, so they are not
in the table. They could go alongside the next group.

## Rules for every new agent

- One narrow job, using only Salesforce data or approved content.
- Works in a Developer Edition org, or lists exactly what else it needs.
- Asks before it writes, and reports only what the action returned.
- Customer-facing agents verify identity before showing any account data.
- Ships with Apex tests, a test script and no company or personal names.

[service]: https://www.salesforce.com/news/stories/ai-service-agents-improve-customer-satisfaction/
[sales]: https://salesforce.com/news/stories/state-of-sales-report-announcement-2026
[roi]: https://www.salesforce.com/news/stories/agentic-ai-leaders-survey-on-roi/
[gartner]: https://www.gartner.com/en/newsroom/press-releases/2026-11-04-gartner-survey-reveals-just-4-percent-of-customer-service-leaders-have-achieved-the-expected-roi-of-their-ai-initiatives
[exchange]: https://dev.to/doriansabitov/state-of-agentexchange-semiannual-analysis-52kj
[internal]: https://inceptasolutions.com/agentforce-use-cases/
