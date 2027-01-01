# Lead_Nurturing

Sales-qualification / lead-nurturing Agentforce agent. A router
delegates to capability subagents that qualify leads, schedule meetings, send
and log follow-up emails, update lead status & score, summarize interactions,
and route qualified leads to sales — logging key actions back to Salesforce.

## Purpose

Give sellers a conversational assistant that works a Lead end-to-end: assess
fit and capture qualification notes, book a meeting, draft/send/log follow-up
emails, adjust status and the `LN_Nurture_Score__c`, summarize recent activity,
and hand the qualified lead to the right owner — all grounded in Salesforce and
written back as Activities.

### What it can do

- Looks up a lead and logs qualification notes.
- Drafts a follow-up, and sends it once you approve.
- Books meetings, and updates status, score and owner after a yes.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                          | The agent answers                                                             | Saved in Salesforce                    |
| ------------------------------------------------ | ----------------------------------------------------------------------------- | -------------------------------------- |
| Look up lead 00Q…                                | The lead's name, company and status.                                          | Nothing                                |
| Draft a follow-up that proposes a call next week | A short email draft. Would you like to send it?                               | Nothing                                |
| Looks good, send it                              | The email was sent and logged. _(refused if the lead has opted out of email)_ | An email to the lead, and its activity |
| Add 10 to the score                              | Repeats the change and asks you to confirm.                                   | Nothing until you say yes              |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Folder                  | Component                                                                                                                                                                                                                                 | Purpose                                                                                                                                                                                   |
| ----------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/`   | `Lead_Nurturing`                                                                                                                                                                                                                          | Agent Script source: router + `qualify_leads`, `schedule_meetings`, `follow_up_emails`, `update_lead_status`, `summarize_interactions`, `route_to_sales` subagents + standard guardrails. |
| `classes/`              | `LN_LookupLead`, `LN_SetLeadStatus`, `LN_RecalcScore`, `LN_LogActivity`, `LN_FetchActivities`, `LN_SaveNote`, `LN_CheckCalendar`, `LN_BookMeeting`, `LN_SendEmail`, `LN_AssignOwner`, `LN_CreateTask`, `LN_LeadIds`, `LN_LeadActionsTest` | Invocable Apex actions, their shared lead Id check, and tests.                                                                                                                            |
| `flows/`                | `LN_Notify_Sales`                                                                                                                                                                                                                         | Emails the new Lead owner.                                                                                                                                                                |
| `genAiPromptTemplates/` | `LN_Draft_Email`, `LN_Generate_Summary`                                                                                                                                                                                                   | Prompt templates for follow-up email drafting and interaction summaries.                                                                                                                  |
| `objects/Lead/fields/`  | `LN_Nurture_Score__c`                                                                                                                                                                                                                     | Numeric nurture/qualification score maintained by the agent.                                                                                                                              |
| `permissionsets/`       | `LN_Lead_Nurturing_Access`                                                                                                                                                                                                                | Grants the agent/integration user access to the objects & fields it uses.                                                                                                                 |

## External Dependencies

- **Einstein / Agentforce (Agent Builder + Prompt Builder + Models)** enabled in the org.
- This is an **employee agent**. It runs as the signed-in user, so it needs no agent user or Messaging channel.
- Standard **Lead**, **Task/Event**, and email/calendar (the scheduling & email flows use standard Salesforce email + Events). No custom objects beyond the `LN_Nurture_Score__c` field.

## Deploy

```bash
sf project deploy start -d agents/Lead_Nurturing --target-org <your-org-alias>
```

Deploy only to a non-production sandbox, scratch, or dev org.

## Post-Deploy Configuration

1. **Permission set** — assign `LN_Lead_Nurturing_Access` to each seller who uses the agent.
2. **Agent access** — give those sellers access to the agent in Setup.
3. **Email deliverability** — set to "All email" in Setup, or follow-up emails will not send.
4. **Working hours** — `LN_CheckCalendar` offers weekday slots from 09:00 to 17:00 in the user's time zone. Change the constants to suit.

Booking a meeting creates a calendar event. It does not email an invitation.
Emails are refused for leads who have opted out, and for drafts that still
contain a placeholder such as `[Your name]`.

Changing a lead, booking and sending each need a clear yes. How this works: [Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Testing

- Preview conversationally: `sf agent preview --api-name Lead_Nurturing --target-org <alias>`.
- Manual: start a session, provide a `lead_id`, and walk each capability (qualify → schedule → follow-up → update → summarize → route); confirm Activities, status/score, and the routed owner update on the Lead.
- Apex tests: `sf apex run test --tests LN_LeadActionsTest --target-org <alias> --wait 10`.

## Owner

Salesforce Agent Library maintainers.
