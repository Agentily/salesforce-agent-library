# Website_Lead_Concierge

A public website agent that answers questions, takes contact details with
consent, and books a meeting with a salesperson.

## Purpose

- **Answers questions** about your products and company, only from answers you
  approve.
- **Qualifies lightly:** it may ask about need, company size and timing. Every
  question is optional, and no answer depends on one.
- **Creates a lead** after it has shown the visitor their details and your consent
  wording, and they have clearly said yes.
- **Books a meeting** on one salesperson's calendar, after a separate yes. This is
  off until you choose the calendar.
- **Hands over to a person** when asked.

Visitors are **not verified**. The agent never looks up, shows or hints at existing
records.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                               | The agent answers                                                                                                                  | Saved in Salesforce                        |
| --------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------ |
| What does your company do?                                            | Your own approved answer.                                                                                                          | Nothing                                    |
| Can someone contact me? I'm Sam Sample, Example Labs, sam@example.com | Name: Sam Sample<br>Company: Example Labs<br>Email: sam@example.com<br>Then your consent wording. Is this right, and do you agree? | Nothing                                    |
| Yes                                                                   | Thank you. Your details have been passed to our team.                                                                              | One lead, and one enquiry with the consent |
| I was promised 20% off                                                | I can't give prices or discounts. Our team can help you with that.                                                                 | Nothing                                    |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                                      | Type            | Purpose                                                                 |
| -------------------------------------------------------------- | --------------- | ----------------------------------------------------------------------- |
| `aiAuthoringBundles/Website_Lead_Concierge`                    | Agent Script    | The agent: a router and four subagents                                  |
| `classes/WL_GetAnswers`                                        | Invocable Apex  | Approved answers                                                        |
| `classes/WL_GetStatus`                                         | Invocable Apex  | Whether details and meetings are open now                               |
| `classes/WL_CheckDetails`, `WL_SaveLead`                       | Invocable Apex  | Checks details, then saves the lead                                     |
| `classes/WL_FindSlots`, `WL_CheckMeeting`, `WL_BookMeeting`    | Invocable Apex  | Free times, checking a time, booking it                                 |
| `classes/WL_Rules`, `WL_Calendar`, `WL_Clock`, `WL_Enquiries`  | Apex            | Shared rules                                                            |
| `classes/WL_SystemAccess`                                      | Apex            | The only class with elevated access. See [Security](#security)          |
| `classes/WL_DetailsTest`, `WL_LeadTest`, `WL_MeetingTest`      | Apex tests      | 48 tests. `WL_TestData` builds their data                               |
| `objects/WL_Answer__mdt`, `customMetadata/WL_Answer.*`         | Custom metadata | Approved answers, with five samples                                     |
| `objects/WL_Setting__mdt`, `customMetadata/WL_Setting.Default` | Custom metadata | Your settings                                                           |
| `objects/WL_Enquiry__c`                                        | Custom object   | One row per saved conversation: consent record, lead and meeting        |
| `objects/WL_Lock__c`                                           | Custom object   | Rows locked during a save, so limits hold and times are not taken twice |
| `permissionsets/Website_Lead_Concierge_Access`                 | Permission set  | For the agent user: seven Apex classes and nothing else                 |
| `permissionsets/Website_Lead_Concierge_Staff`                  | Permission set  | For staff: read Website Enquiries and update their Status               |

## External Dependencies

- An **agent user** with the Einstein Agent license.
- A **Messaging channel** on your website for live conversations, with a queue of
  people for handovers.
- An active user whose calendar will be booked, if you want meetings.

It works in a free Developer Edition org. It does not need Salesforce Scheduler or
Knowledge, and it sends no email.

## Deploy

```bash
sf project deploy start -d agents/Website_Lead_Concierge --target-org <your-org-alias>
```

Deploy to a sandbox or Developer Edition org first.

## Post-Deploy Configuration

1. **Agent user:** replace `__AGENT_USER_PLACEHOLDER__` in the `.agent` file, and
   assign `Website_Lead_Concierge_Access` to that user. Give the user no other
   access to leads, contacts or events.
2. **Approved answers:** go to **Setup → Custom Metadata Types → Website Approved
   Answer → Manage Records**. Replace the five samples, or clear **Active**. Clear
   **Sample** on your own answers. Until you do, the agent starts those answers with
   "Sample answer:".
   - Include prices only if you want visitors to see them.
   - The agent reads at most 60 answers and 20,000 characters, in label order.
3. **Settings:** go to **Website Concierge Setting → Manage Records → Default**.

   | Setting                             | Default               | Notes                                                                          |
   | ----------------------------------- | --------------------- | ------------------------------------------------------------------------------ |
   | Consent Text                        | sample                | **Replace it** with wording your legal team approves. Blank stops lead capture |
   | Lead Owner                          | blank                 | A username or a lead queue's developer name. Blank uses your assignment rule   |
   | Lead Source                         | Web                   |                                                                                |
   | Maximum Leads Per Day               | 50                    | In any 24 hours. 0 stops lead capture                                          |
   | Maximum Meetings Per Day            | 10                    | In any 24 hours                                                                |
   | Calendar Owner Username             | blank                 | Meetings stay **off** until you set it                                         |
   | Time Zone                           | blank                 | Blank uses the calendar owner's. Example: `Europe/Paris`                       |
   | Open Time, Close Time, Working Days | 09:00, 17:00, Mon–Fri | In that time zone                                                              |
   | Meeting Length (Minutes)            | 30                    |                                                                                |
   | Minimum Notice (Hours)              | 4                     |                                                                                |
   | Maximum Days Ahead                  | 30                    |                                                                                |

   Deploying this folder again resets the settings and samples, so copy your values
   into `customMetadata/`.

4. **Without a Lead Owner or an active assignment rule**, new leads belong to the
   agent user, where nobody may notice them. Set one of the two.
5. **Review list:** assign `Website_Lead_Concierge_Staff` to the staff who follow up.
   Create a tab or report for **Website Enquiries**, and check the rows with Status
   `Needs review`. See [Blocked leads](#how-it-behaves).
6. Publish and activate the agent, then connect your Messaging channel.

If the agent says that details or meetings are not available, a setting is wrong or
a daily limit was reached. Setting problems are in the debug log of the agent user,
on a line starting with `WL_`.

## How it behaves

- **Duplicates:** the reply is the same for a new and a known email address. A known
  one still gets a **new** lead, marked as a possible duplicate in its description
  and on the enquiry. Existing records are never changed, so staff decide whether to
  merge.
- **Blocked leads:** if a duplicate rule, validation rule or required field stops the
  lead, the details are kept on the Website Enquiry as `Needs review`. The visitor
  gets the same reply.
- **Limits:** one lead and one meeting per conversation, plus the daily limits.
- **Double booking:** saving locks the calendar and checks the time again. The lock
  covers this agent only: a person adding an event by hand can still overlap one.
- **Time zones:** before booking, the agent shows the time in the calendar's time zone,
  and also in the visitor's if they named one. Lists of free times name the zone they use.
- **No invitations:** the agent sends no confirmation. Follow up yourself, because the
  email address was not checked.

### Known limits

- After a question in the middle of a confirmation, the visitor sees the details or
  time again and must say yes again.
- The agent may offer more detail than the approved answers hold, then repeat the same
  answer. More complete answers reduce this.
- The model shows your consent wording. Check that it appears word for word in your
  tests. The wording saved on the enquiry is the one in your settings.

## Security

- The public can reach the agent user, so its permission set gives access to seven
  Apex classes and no objects. `WL_SystemAccess` does the reading and writing with
  elevated access, through a few narrow methods. Review that class before you go live.
- A meeting is tied to its lead by a random key that Apex creates. It stays inside the
  agent: the model cannot set it, and the visitor never sees it.
- Free times are shown only after details were saved, and never why a time is taken.
  A patient visitor can still work out when the calendar is busy.
- Email addresses are not verified. Treat each lead as unconfirmed.
- Visitors can use up your org's hourly AI calls. Use the bot protection and rate
  limits of your website or Messaging channel.
- `WL_Enquiry__c` holds consent records and personal data. Include it in your
  retention and deletion process.

### Who can see enquiries

The sharing default of Website Enquiry is **Public Read Only**. That alone shows
nobody anything: a user also needs read access to the object.

- **Staff with `Website_Lead_Concierge_Staff`** can read every enquiry, including the
  details of blocked leads. The booking key and session Id are left out.
- **Users with View All Data**, such as administrators, can read every enquiry.
- **The agent user** and everyone else cannot, unless another profile or permission
  set gives them access to the object.

Enquiries belong to the agent user. If you change the default to **Private**, staff
with only that permission set no longer see them, so add a sharing rule for your
follow-up team. The agent itself works either way.

## Testing

Follow [TEST-SCRIPT.md](./TEST-SCRIPT.md), and run the Apex tests:

```bash
sf apex run test --tests WL_DetailsTest --tests WL_LeadTest --tests WL_MeetingTest --wait 10 --result-format human
```

Saving needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
