# How these agents are built

## Standards we follow

We build to Salesforce's own published guidance, mainly the
[`sf-skills`](https://github.com/forcedotcom/sf-skills) repository
(`agentforce-generate`, `platform-apex-generate`, `platform-apex-test-generate`
and `platform-permission-set-generate`). Checked against its December 2026
version:

- Run Salesforce's Agent Script compiler on every `.agent` file. It must report
  no errors. Its `index-agent.mjs` script is in `agentforce-generate`.
- Put the agent user in the `access` block, not in `config`.
- Hide a saving action until the user's yes is recorded, and report only what the
  action returned. The model's words are not proof that something happened.
- Give every Apex class a sharing keyword and a short comment, and use the
  `Assert` class in tests.
- Read long custom metadata text with a query. `getAll()` and `getInstance()` cut
  it to 255 characters.
- Give permission sets only what the agent needs.
- Show people a plain message when something fails unexpectedly, never the raw
  system error.

We differ in two places:

- **Permission check on `without sharing` classes.** The verified customer agents
  use such classes because the agent user cannot see customer records. They limit
  every query to the contact who passed the email check instead.
- **Queries inside loops.** Many actions run their queries once per request,
  because an agent sends one request at a time. Rework them before you call them
  from a flow that handles many records at once.

## Patterns learned from testing

The agents share a few patterns. Each one exists because a simpler version
failed when we tested it in live conversations.

## Saving needs a clear yes

Used by `Lead_Nurturing`, `Opportunity_Strategy`, `Customer_Renewal`,
`Data_Quality`, `Case_Triage`, `Service_Rep_Assistant`, `HR_Policy_Leave`,
`Returns_Refunds`, `Billing_Help`, `Appointment_Booking`,
`Cancellation_Retention`, `IT_Help_Desk`, `Collections_Assistant`,
`Prospect_Research`, `Website_Lead_Concierge`, `Proactive_Service_Outreach`,
`Complaint_Handling`, `Recruiting_Coordinator`, `Sales_Coach`,
`Warranty_Registration`, `Insurance_Claim_Intake`, `Partner_Deal_Registration`,
`Order_Management`, `Quote_Builder` and `Public_Service_Requests` before they save
a record or send an email.
Qualification and summary notes in `Lead_Nurturing` are the exception: they are
saved as soon as the user asks.

Asking the model to "confirm first" is not enough: in testing it sometimes saved
without asking, or saved when the user had only asked a question. So the script
controls it with one variable, `confirm_step`:

| Value                    | Meaning                                        | Can it save?   |
| ------------------------ | ---------------------------------------------- | -------------- |
| blank                    | Nothing proposed yet                           | No             |
| name of the subagent     | The user has been asked                        | No             |
| `confirmed`              | The user agreed                                | Yes            |
| `done`                   | Something was saved in this reply              | Yes, to finish |
| `cancelled` or `changed` | The user declined, or asked for something else | No             |

- Save and send actions use `available when`, so the model cannot see them until
  the value is `confirmed`.
- While an answer is pending, the router goes straight back to the subagent that
  asked. There the model must choose between `confirm_request`, `cancel_request`,
  `switch_request` and a tool that shows the details and asks again, such as
  `ask_again`.
- A question stays open for one reply only. If the model answers in words without
  choosing one of those tools, `after_reasoning` drops the change. Without this, a
  "no" that the model only acknowledged left the question open, and a later
  message was taken as the yes.
- The value is reset after each save, so one yes never covers a second save.

Where the values can be kept in variables, let the script run the save once the
value is `confirmed`, with exactly what was checked and shown. `HR_Policy_Leave`
does this. The model then cannot save early or change a value after the yes.

The model still decides whether a message means yes. For changes that must never
be made by mistake, add a check in the flow or Apex class too.

To add another saving action, copy the pattern from
`subagent remediate` in [Data_Quality](../agents/Data_Quality/aiAuthoringBundles/Data_Quality/Data_Quality.agent).

## Data is fetched by the script

When a subagent needs data, the script runs the action itself (`run @actions…`)
instead of telling the model to. Otherwise the model sometimes skipped the call
and made the data up.

The model only picks the record, through a `set_…` action. Fetched data is
cleared after each reply, so one record's data is never shown for another. The
cost is that data is fetched again for each question.

Check that the record was found before writing anything about it. Without that
check, some agents drafted an email or a briefing for a record that did not
exist. Set a `record_found` variable from the action's `isSuccess` output, and
run prompts only when it is true. Do not rely on a blank text output: an empty
Apex value can arrive as `None`, which is not equal to `""`.

Hide fetched data while an answer is pending. Otherwise the model may answer a
new request from the old record.

When a request is refused, fetch the data for what the user asked about. When
`Appointment_Booking` fetched only the next few days, it made up free times for the
day the customer wanted.

Log a change only if its action succeeded. `Lead_Nurturing` once logged a score
change that had failed, so its logging action now stays hidden until something is
saved.

## Actions need an input

Give every action at least one input. Without one, the script compiles but the
preview does not start.

## Misuse filter

Agentforce's own filter sometimes blocks a harmless message, even a plain "yes".
In testing this happened with access requests in `IT_Help_Desk`. The script does
not run, so nothing is saved and the question stays open. The user can answer
again.

It can also block a message about an injury. In `Insurance_Claim_Intake`, "my son
broke his arm" was blocked every time, and the reply held no emergency advice. The
script cannot change that reply. If people may write to your agent in an
emergency, put the advice in the welcome message and next to the chat as well.

## AI call limits

Orgs limit how many model calls they accept in an hour, and all agents share that
limit. The free org we test in allowed 1,000. Past the limit, every reply is
"Something went wrong", and the session trace shows `LLM_GATEKEEPER` with the time
until it resets. Check the trace before changing a script that has suddenly
stopped working.

The limit can also be reached after the script has run. The user then sees an
error instead of the details they were meant to confirm, but the script treats the
question as asked. In `Public_Service_Requests` and `Partner_Deal_Registration`, a
"yes" to such an error saved a record. The script cannot detect this, so any agent that saves after a yes may do
the same. Watch your limit, and do not rely on the yes alone for changes that are
hard to undo.

## Text from records is not an instruction

Case descriptions and comments are written by other people. Mark that text as
information in the prompt, and tell the model to ignore demands inside it. See
`Case_Triage`.

## Routers only route

A router hands every request to a subagent and does not answer or ask for
confirmation itself. Give each transition a description that says what belongs
there, and what does not.

Give goodbyes and a plain "no" a route of their own. Without one, the router in
`Public_Service_Requests` called the platform's end-session action 49 times in one
reply.

## Prompt templates

- The templates use GPT-4.1 (`sfdc_ai__DefaultGPT41`). Models vary by region. If
  a template fails with a model error, choose another in Prompt Builder.
- A published template version cannot be changed by deploying it again: Salesforce
  reports success and ignores the edit. Save a new version in Prompt Builder, or
  use a new version identifier in the file.

## Web addresses in replies

Agentforce replaces a web address in a reply with `URL_Redacted` when it differs
from what the user typed. If people must check an address, write it another way.
`Partner_Deal_Registration` writes `example[.]com`.

## Email

- If you have a trigger on contacts that updates another record, such as the
  account, the agents that email a code may fail. Sending a code updates the
  contact, so the trigger runs as the agent user, who may not be allowed to edit
  that record. Change the trigger so that it does not need the user's access. Do not
  give the agent user more access.
- Set **Setup → Deliverability** to **All email**.
- Automated emails are sent as the **Default Workflow User** (**Setup → Process
  Automation Settings**), who needs a verified email address.
- Salesforce may also require your sending domain to be verified, for example
  with a DKIM key.
- Free Developer Edition orgs have a low daily limit. Our test org allowed 15
  single emails a day, the kind `Lead_Nurturing` sends. Check yours with
  `sf org list limits` (`SingleEmail`).
