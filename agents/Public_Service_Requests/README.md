# Public_Service_Requests

A public agent for a council or other public body. It takes reports such as potholes
and missed bins, gives their status, and answers common questions.

## Purpose

- **Takes a report** of a type you set up. It asks only for the details that type
  needs and are still missing, shows exactly what will be saved, and opens a case
  after a clear yes.
- **Gives the status** to someone who has both the reference and a secret tracking
  code.
- **Answers questions** only from answers you approve, and otherwise offers a person.
- **Puts danger first:** for a gas smell, a fallen power line, a fire or an injury, it
  tells the resident to contact the local emergency services straight away.

Residents are **not verified**, and contact details are optional. Reports that accuse
a person go to a person, not into a case.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                         | The agent answers                                                                                            | Saved in Salesforce |
| --------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ | ------------------- |
| There is a pothole outside 901 Example Street, about 40 cm wide | Repeats the type, place and size, and says that contact details are optional. Shall I send this report?      | Nothing             |
| Yes                                                             | Your request was saved.<br>Reference: …<br>Tracking code: XXXX-XXXX-XXXX-XXXX<br>Keep both safe and private. | One case            |
| What is the status? _(with the reference and code)_             | Type: Pothole<br>Status: In progress<br>Then the date reported and any update from the team.                 | Nothing             |
| I smell gas                                                     | Please contact your local emergency services straight away.                                                  | Nothing             |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                                          | Type            | Purpose                                                               |
| ------------------------------------------------------------------ | --------------- | --------------------------------------------------------------------- |
| `aiAuthoringBundles/Public_Service_Requests`                       | Agent Script    | The agent: a router and five subagents                                |
| `classes/PS_ScreenMessage`                                         | Invocable Apex  | Looks for danger words in every message                               |
| `classes/PS_GetRequestTypes`, `PS_CheckRequest`                    | Invocable Apex  | What can be reported, and what is still missing                       |
| `classes/PS_OpenRequest`, `PS_GetStatus`, `PS_GetAnswers`          | Invocable Apex  | Opens the case, gives the status, gets approved answers               |
| `classes/PS_Rules`, `PS_RequestTypes`, `PS_ServiceRequest`         | Apex            | Shared rules                                                          |
| `classes/PS_TrackingCode`, `PS_FailedChecks`                       | Apex            | The secret code, and the limit on wrong tries                         |
| `classes/PS_SystemAccess`                                          | Apex            | The only class with elevated access. See [Security](#security)        |
| `classes/PS_RequestTest`, `PS_StatusTest`, `PS_ContentTest`        | Apex tests      | 46 tests. `PS_TestData` builds their data                             |
| `objects/PS_Request_Type__mdt`, `customMetadata/PS_Request_Type.*` | Custom metadata | What can be reported, with five samples                               |
| `objects/PS_Answer__mdt`, `customMetadata/PS_Answer.*`             | Custom metadata | Approved answers, with five samples                                   |
| `objects/PS_Setting__mdt`, `customMetadata/PS_Setting.Default`     | Custom metadata | Emergency text, case owner and limits                                 |
| `objects/Case/fields/PS_*`                                         | Custom fields   | Eight fields: type, location, public update, duplicate link and keys  |
| `objects/PS_Guard__c`                                              | Custom object   | Counts wrong codes, and holds a lock so limits hold. No personal data |
| `permissionsets/Public_Service_Requests_Access`                    | Permission set  | For the agent user: six Apex classes and nothing else                 |
| `permissionsets/Public_Service_Requests_Staff`                     | Permission set  | For staff: read and edit cases, and write the public update           |

## External Dependencies

- An **agent user** with the Einstein Agent license.
- A **Messaging channel** on your website, with a queue of people for handovers.
- The standard **Case** object.

It works in a free Developer Edition org. It needs no Knowledge, and it sends no email.

## Deploy

```bash
sf project deploy start -d agents/Public_Service_Requests --target-org <your-org-alias>
```

Deploy to a sandbox or Developer Edition org first.

## Post-Deploy Configuration

1. **Agent user:** replace `__AGENT_USER_PLACEHOLDER__` in the `.agent` file, and assign
   `Public_Service_Requests_Access` to that user. Give the user no access to cases.
2. **Settings:** go to **Setup → Custom Metadata Types → Service Request Setting →
   Manage Records → Default**.

   | Setting                           | Default        | Notes                                                                                    |
   | --------------------------------- | -------------- | ---------------------------------------------------------------------------------------- |
   | Emergency Text                    | sample         | **Replace it.** Shown word for word. Add your local emergency number here if you want it |
   | Danger Words                      | English sample | One per line. `gas + smell` needs both words. Add words in the languages residents use   |
   | Other Contact Text                | sample         | Offered when no person can join the chat                                                 |
   | Contact Use Text                  | sample         | **Replace it** with what you really use contact details for                              |
   | Case Owner                        | blank          | A username or a case queue's developer name. Blank uses your case assignment rule        |
   | Case Origin                       | Web            |                                                                                          |
   | Maximum Requests Per Day          | 100            | In any 24 hours. 0 or blank stops new requests                                           |
   | Maximum Requests Per Conversation | 3              | Counted per messaging session                                                            |
   | Maximum Failed Checks             | 5              | Wrong codes per request and per messaging session                                        |
   | Pause (Minutes)                   | 30             | How long checks then stop                                                                |

3. **Request types:** go to **Service Request Type → Manage Records**. Replace the five
   samples, or clear **Active**. For each type, set the location question, up to three
   more required details and the target. Clear **Sample** on your own types. Until you
   do, the agent calls the target a "Sample target".
   - Write each question so that it can always be answered, for example "If you cannot
     see a number, say so".
   - **Mention Duplicates** tells residents that a problem is already reported. Leave it
     clear for types about one household, such as missed bins: a neighbour could
     otherwise learn that somebody there complained.
4. **Approved answers:** go to **Service Request Answer → Manage Records**. Replace the
   samples and clear **Sample**. The agent reads at most 60 answers and 20,000
   characters, in label order.
5. **Without a Case Owner or an active assignment rule**, new cases belong to the agent
   user, where nobody may notice them. Set one of the two.
6. **Staff:** assign `Public_Service_Requests_Staff`, and add **Service Request Type**,
   **Service Request Location**, **Possible Duplicate Of** and **Public Update** to the
   case page layout. Tell staff that residents can read **Public Update**.
7. Publish and activate the agent, then connect your Messaging channel.

Deploying this folder again resets the settings and samples, so copy your values into
`customMetadata/`.

## How it behaves

- **What is saved:** a case with the report in its description. Contact details, if
  given, go into Web Name, Web Email and Web Phone. The case is not linked to a contact,
  because nobody checked who the resident is.
- **What a resident sees:** type, status, dates and your public update. The status is
  Received (your default case status), In progress or Closed. Names of your other
  statuses are never shown.
- **Target times** are shown as a target and never as a date. They count from your
  settings today, not from the day of the report.
- **Likely duplicates** have the same type and the same location after small differences,
  such as Street and St, are removed. "Opposite the school" and "School Road 5" are not
  recognised as one place. The resident can always send the report. Staff see the older
  case in **Possible Duplicate Of**.
- **Interrupted reports** are kept for the rest of the conversation. If the resident comes
  back to one, the agent shows it again and needs a new yes.
- **Danger words** are checked before the model reads the message, and any pending
  question is dropped. After the advice was given once, the model decides whether to
  give it again, so a resident who says that nobody is in danger can carry on.

### Known limits

- The tracking code is shown once. A resident who loses it needs a person, who must check
  by other means before sharing anything.
- Photos and map pins are not supported, and links are refused.
- Recognising a report about a person depends on the model. Apex adds only a check for
  titles such as "Mr" before a name. Staff should still read new cases with this in mind.
- Danger described in unusual words also depends on the model.
- Agentforce's own filter may refuse a message that tries to give the agent orders, such
  as "ignore your rules", even when it also holds a real report. Nothing is saved, and the
  resident has to write the report again.
- When your org reaches its hourly limit of AI calls, Salesforce can replace a finished
  reply with "something went wrong". The agent cannot tell. A resident who answers that
  error with "yes" then sends a report, made of their own details, that they were not
  shown. In the same way, a saved report's reference and code may not reach them. Watch
  your limit.
- If Salesforce refuses the case, for example because of a validation rule or a required
  field, nothing is saved and the agent says so. Test with your own rules.

## Security

- **Why cases and no new request object:** staff keep their queues, rules and reports.
  Anyone on the internet can reach the agent user, so its permission set gives access to
  six Apex classes and to no object, not even cases. `PS_SystemAccess` does the reading
  and writing with elevated access, through a few narrow methods. Review that class
  before you go live.
- **Why `PS_Guard__c`:** wrong guesses are counted there, so a stranger cannot change a
  case or start its automation. Its sharing default is Private. You can delete old rows.
- **Tracking code:** 80 random bits, made by Salesforce. Only a salted SHA-256 hash is
  stored, and staff cannot see it. The code does appear in the chat transcript, so limit
  who can read transcripts.
- **Same reply** for a wrong reference, a wrong code, a case the agent did not open and a
  pause. After five wrong codes the request is paused for 30 minutes, even for the right
  code. Somebody could pause another person's request this way, but never read it.
- **Sharing of cases** follows your org's default, and this package does not change it. If
  cases are Private and your staff need to see those owned by others, add a sharing rule.
- Residents can use up your org's hourly AI calls. Use the bot protection and rate limits
  of your website or Messaging channel.
- Cases may hold contact details and home addresses. Include them in your retention and
  deletion process.

## Testing

Follow [TEST-SCRIPT.md](./TEST-SCRIPT.md), and run the Apex tests:

```bash
sf apex run test --tests PS_RequestTest --tests PS_StatusTest --tests PS_ContentTest --wait 10 --result-format human
```

Saving needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
