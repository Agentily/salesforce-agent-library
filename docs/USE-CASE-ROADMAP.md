# Roadmap

The library has **23 agents** you can use now, listed in the
[README](../README.md#agents). **10 more are planned**, listed below.

## Planned agents

Ranked in December 2026. Ties are listed in the order we would build them.

| #   | Agent                           | Who uses it   | What it does                                                                  | Demand | Gap | Fit | Total |
| --- | ------------------------------- | ------------- | ----------------------------------------------------------------------------- | ------ | --- | --- | ----- |
| 1   | Proactive Service Outreach      | Service teams | Finds customers affected by an issue, drafts approved updates                 | 5      | 4   | 3   | 12    |
| 2   | Complaint Handling              | Service teams | Logs complaints, tracks deadlines, drafts responses for review                | 3      | 4   | 5   | 12    |
| 3   | Recruiting Coordinator          | HR            | Answers candidates, schedules interviews, drafts updates; never scores people | 4      | 4   | 4   | 12    |
| 4   | Sales Coach                     | Sellers       | Role-plays calls, scores against your playbook, supports onboarding           | 4      | 3   | 5   | 12    |
| 5   | Warranty & Product Registration | Customers     | Registers products, checks cover, opens claims                                | 3      | 4   | 4   | 11    |
| 6   | Insurance Claim Intake          | Policyholders | Collects first notice of loss, lists documents, opens the claim               | 4      | 3   | 4   | 11    |
| 7   | Partner Deal Registration       | Partners      | Checks conflicts, registers the deal, reports status                          | 3      | 4   | 4   | 11    |
| 8   | Public Service Requests         | Residents     | Takes requests, checks required details, gives status                         | 3      | 4   | 4   | 11    |

**Order Management** and **Quote Builder** are also planned. They have not been
scored yet.

## How they are ranked

Each planned agent is scored 1 to 5 on three things, and the scores are added:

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

## Rules for every agent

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
