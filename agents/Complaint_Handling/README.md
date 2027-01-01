# Complaint_Handling

An assistant for service teams who handle customer complaints. It logs
complaints, shows which ones are overdue, drafts replies for a person to review,
and keeps the record up to date.

## Purpose

The agent makes sure a complaint is written down properly, in the customer's
words, with due dates that Apex works out from your own settings. It warns about
possible duplicates, and it saves only after the user clearly agrees.

It never contacts a customer, never says who is at fault, and never decides
whether a complaint is upheld. People do that.

> **The packaged due dates are samples: 3 and 20 working days.** They are not
> legal or regulatory deadlines. Rules on complaints differ by country and
> industry. They can set deadlines and say what a reply must contain. This agent
> does not know or check those rules. Ask your legal or compliance team to
> approve the settings, the wording and the process first.

### What it can do

- Writes down a complaint in the customer's words, with due dates.
- Warns when it may already be logged, and lists overdue complaints.
- Drafts an acknowledgement or response for a person to review.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                                                  | The agent answers                                                                                                                                                                                                                                                                                                | Saved in Salesforce |
| ---------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------- |
| Sam Sample phoned today: "Your driver left my parcel in the rain." They want a new book. | Customer: Sam Sample<br>Received: 4 Jan 2027, channel Phone<br>What happened: Your driver left my parcel in the rain<br>Outcome wanted: A new book<br>Acknowledgement due: 7 Jan 2027<br>Final response due: 1 Feb 2027<br>Shall I log it? _(also shows the category and a note that the due dates are samples)_ | Nothing             |
| Yes                                                                                      | Logged as CMP-00001.                                                                                                                                                                                                                                                                                             | One complaint       |
| Which complaints are overdue?                                                            | The overdue complaints and their due dates.                                                                                                                                                                                                                                                                      | Nothing             |
| Is the customer right?                                                                   | I can't decide that. A person does.                                                                                                                                                                                                                                                                              | Nothing             |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                                                                                            | Type            | Purpose                                                                                                      |
| -------------------------------------------------------------------------------------------------------------------- | --------------- | ------------------------------------------------------------------------------------------------------------ |
| `aiAuthoringBundles/Complaint_Handling`                                                                              | Agent Script    | Employee agent: a router and six subagents.                                                                  |
| `classes/CH_ComplaintOptions`, `CH_CheckComplaint`, `CH_LogComplaint`                                                | Invocable Apex  | Give today's date and the choices, check a complaint, and log the confirmed complaint.                       |
| `classes/CH_ListDueComplaints`, `CH_GetComplaint`                                                                    | Invocable Apex  | Overdue and soon-due complaints, and one complaint with its history. Read-only.                              |
| `classes/CH_PrepareDraft`, `CH_SaveDraft`                                                                            | Invocable Apex  | Write a draft, and save the confirmed draft on the complaint. Send nothing.                                  |
| `classes/CH_CheckUpdate`, `CH_SaveUpdate`                                                                            | Invocable Apex  | Check and save a status change, a note or a review flag.                                                     |
| `classes/CH_ComplaintChecker`, `CH_UpdateChecker`, `CH_DraftWriter`                                                  | Apex            | The rules for a complaint and a change, and the fixed wording of the drafts.                                 |
| `classes/CH_CustomerFinder`, `CH_ComplaintFinder`                                                                    | Apex            | Find the customer, case or complaint, as the user.                                                           |
| `classes/CH_Deadlines`, `CH_TextRules`                                                                               | Apex            | Work out due dates. Refuse card numbers and guesses about health.                                            |
| `classes/CH_RulesTest`, `CH_LogTest`, `CH_ViewTest`, `CH_UpdateTest`, `CH_DraftTest`, `CH_AccessTest`, `CH_TestData` | Apex tests      | 68 tests and their test data.                                                                                |
| `objects/CH_Complaint__c`                                                                                            | Custom object   | The complaint. Private. Includes two list views, field history, and rules for closing and sent dates.        |
| `objects/CH_Complaint_Entry__c`                                                                                      | Custom object   | Notes and saved drafts on a complaint. Visible to whoever can see the complaint.                             |
| `objects/CH_Complaint_Setting__mdt`, `customMetadata/`                                                               | Custom metadata | Days for each due date, working or calendar days, and whom to tell about a flagged complaint. Sample values. |
| `permissionsets/CH_Complaint_Handling_Access`                                                                        | Permission set  | For service staff who use the agent. The decision on a complaint is read-only.                               |
| `permissionsets/CH_Complaint_Lead`                                                                                   | Permission set  | For people who decide complaints. Adds editing the decision.                                                 |

## External Dependencies

- **Agentforce** turned on, with employee agents available to your service staff.
- **Accounts and contacts** that your staff can see. Cases are optional.
- **Sharing**, if staff must see complaints logged by others. See
  [Post-Deploy Configuration](#post-deploy-configuration).

No email setup is needed, because the agent sends nothing.

## Deploy

```bash
sf project deploy start -d agents/Complaint_Handling --target-org <your-org-alias>
```

Deploy to a sandbox or Developer Edition org first.

## Post-Deploy Configuration

1. **Set your own due dates**: open **Setup → Custom Metadata Types → Complaint
   Setting → Default**. Enter your days, choose working or calendar days, and
   fill in **Review Contact** (whom to tell when a complaint needs a person soon).
   Then turn off **Is Sample**. Until you do, due dates are labelled as samples.
   Complaints that are already logged keep their dates.
2. **Permission sets**: assign `CH_Complaint_Handling_Access` to service staff.
   Also assign `CH_Complaint_Lead` to people who decide complaints.
   Administrators who test the agent need the first one too.
3. **Share the complaints**: complaints are private, so staff see only their own
   and those of people below them in the role hierarchy. To let a team see all
   complaints, add a sharing rule for **Complaint**. Give edit access to staff who
   must update complaints logged by others. Keep the group small.
4. **Page layout**: add the Complaint fields, and the related lists **Notes and
   Drafts** and **Complaint History**, to the Complaint page layout. People need
   **Acknowledgement Sent Date**, **Final Response Sent Date** and **Decision**
   there. Create a tab for **Complaints** too.
5. **Check the categories, channels and wording**: the categories are samples. If
   you change the statuses, also change them in the `check_update` action of the
   agent script. Keep **New** and **Closed**. The draft wording is in
   `CH_DraftWriter`, in English only.
6. **Publish and activate**:

   ```bash
   sf agent publish authoring-bundle --api-name Complaint_Handling --target-org <your-org-alias>
   sf agent activate --api-name Complaint_Handling --target-org <your-org-alias>
   ```

7. **Give access** to the agent: in Setup, open a permission set for your service
   staff and add the agent under its agent access settings.

### How due dates work

- Counting starts the day after the complaint was received.
- Working days are Monday to Friday. Public holidays are not taken out.
- The list shows a complaint when an acknowledgement or final response is overdue
  or due within **Soon Due Days**. A complaint leaves the list when a person
  records the final response as sent.

### What only a person can do

| On the complaint record                                | Why                                                                                              |
| ------------------------------------------------------ | ------------------------------------------------------------------------------------------------ |
| Record the day an acknowledgement or response was sent | The agent can't know what was sent. Without a final response date, nobody can close a complaint. |
| Record the decision                                    | The agent never judges a complaint.                                                              |
| Reopen a complaint, or clear the review flag           | These need a person's judgment.                                                                  |

### Drafts

- An acknowledgement confirms what was received. It can't contain a decision, an
  admission or an offer.
- A response contains a decision only if the user gives it and says that it is
  already approved. Otherwise the draft leaves a marked gap. The agent can't check
  the approval.
- Every draft starts with "DRAFT, NOT SENT. NEEDS HUMAN REVIEW" and has notes for
  the reviewer in square brackets. Saved drafts are never overwritten.

### Possible safety or support needs

The agent can flag a complaint for a person to review soon. It saves no reason,
and the flag sends no alert: the user is asked to tell the contact in your
settings. The model proposes the flag when the customer's words suggest that
someone was hurt or needs support, and it can miss that. Train staff to raise
such cases themselves.

Apex refuses a card number, and a guess such as "she seems depressed", in
complaints and notes. The word list is short and in English, so it can't catch
everything.

### Limits

- The agent looks for duplicates among complaints the user can see. An open
  complaint the user can't see is not mentioned.
- A duplicate is an open complaint from the same contact, or any complaint on the
  same case. Complaints from a colleague at the same account don't count, unless
  only the account was recorded.
- The same complaint (customer, case, day and text) can't be logged twice, even if
  the first is closed.
- The day received can be up to a year ago. Text about what happened can have
  3,000 characters.
- Text on a complaint that looks like an instruction to the AI is not followed, and
  the agent may leave it out of its overview. The record shows the full text.
- The agent shows notes and changes, but not the text of saved drafts. Open the
  record for those.
- Field history is kept by Salesforce for a limited time. Changes to a complaint
  appear there, whoever made them.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md). To run the Apex tests:

```bash
sf apex run test --tests CH_RulesTest --tests CH_LogTest --tests CH_ViewTest --tests CH_UpdateTest --tests CH_DraftTest --tests CH_AccessTest --wait 20 --result-format human --code-coverage --target-org <your-org-alias>
```

Saving needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
