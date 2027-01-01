# IT_Help_Desk

An AI assistant for employees. It works through common IT problems with steps
you approve, logs IT tickets and access requests, and shows employees their own
tickets.

## Purpose

- **Troubleshooting:** gives one approved step at a time and asks whether it
  worked. Without an approved answer it says so and offers a ticket.
- **Tickets:** shows the summary, what was tried and the effect on work, and logs
  a case after a clear yes.
- **Access requests:** logs the system, reason and date for a person to decide
  on. **It never grants or approves access.**
- **Security incidents:** skips troubleshooting, gives your security contact and
  offers an urgent ticket.
- **Ticket status:** shows only tickets the employee logged themselves.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                                                             | The agent answers                                                                                                                           | Saved in Salesforce |
| --------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- | ------------------- |
| My printer won't print                                                                              | One approved step to try. Did that work?                                                                                                    | Nothing             |
| Log a ticket: my dock does not charge my laptop. I tried another cable. I can only work three hours | IT problem: Dock does not charge the laptop<br>Already tried: Another cable<br>Effect on work: Can only work three hours<br>Shall I log it? | Nothing             |
| Yes                                                                                                 | Your ticket is logged. The number is 00001234.                                                                                              | One case            |
| I can't sign in. My password is …                                                                   | Please don't share your password, and change it now. _(does not repeat it)_                                                                 | Nothing             |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                            | Type            | Purpose                                                                 |
| ------------------------------------ | --------------- | ----------------------------------------------------------------------- |
| `aiAuthoringBundles/IT_Help_Desk`    | Agent Script    | The agent: a router and seven subagents                                 |
| `customMetadata/IT_Answer.*`         | Custom metadata | Approved answers. **The three supplied ones are samples**               |
| `customMetadata/IT_Setting.Default`  | Custom metadata | IT contact, security contact and queue. Empty until you fill it in      |
| `objects/IT_*__mdt`                  | Metadata types  | The types and fields of the two above                                   |
| `objects/Case/.../IT_Ticket_Type__c` | Custom field    | Marks IT tickets. Blank on every other case                             |
| `classes/IT_HelpDeskInfo`            | Invocable Apex  | Today's date, the topics and the contacts                               |
| `classes/IT_GetStep`                 | Invocable Apex  | One step of an approved answer                                          |
| `classes/IT_CheckTicket`             | Invocable Apex  | Checks and words a ticket. Saves nothing                                |
| `classes/IT_LogTicket`               | Invocable Apex  | Checks again and logs the case. The only write                          |
| `classes/IT_MyTickets`               | Invocable Apex  | Status of the employee's own tickets                                    |
| `classes/IT_TicketRules`             | Apex            | Rules, limits and wording for every ticket                              |
| `classes/IT_SecretFilter`            | Apex            | Removes text that looks like a password or code                         |
| `classes/IT_OwnTickets`              | Apex            | Reads the running user's own IT tickets, and no others                  |
| `classes/IT_Config`                  | Apex            | Reads the custom metadata                                               |
| `classes/IT_TicketRequest`           | Apex            | The ticket details passed to the check and to the save                  |
| `classes/IT_*Test`, `IT_TestData`    | Apex tests      | 35 tests, including refusals, missing access and other people's cases   |
| `permissionsets/IT_Help_Desk_Access` | Permission set  | For employees: the actions, the answers, and reading and creating cases |

## External Dependencies

- Agentforce turned on. This is an **employee agent**: it runs as the signed-in
  user and needs no agent user or messaging channel.
- Employees need a licence that includes **Cases**. Salesforce Platform licences
  do not.
- A free Developer Edition org has everything needed.

## Deploy

```bash
sf project deploy start -d agents/IT_Help_Desk --target-org <your-org-alias>
```

Deploy to a sandbox or Developer Edition org first. Deploying again puts back the
sample answers and the empty settings, so keep your own values in your copy of
`customMetadata/`.

## Post-Deploy Configuration

1. **Approved answers:** in **Setup → Custom Metadata Types → IT Help Desk
   Answer → Manage Records**, edit or switch off the three records labelled
   `SAMPLE`, then add your own. They are generic examples that nobody in your
   company has approved.

   | Field    | What to enter                                                   |
   | -------- | --------------------------------------------------------------- |
   | Topic    | The problem, in a few words                                     |
   | Symptoms | How employees describe it. Helps the agent choose the answer    |
   | Steps    | One step per line, in order. The agent gives one line at a time |
   | Active   | Only active answers are used                                    |

2. **Contacts:** in **IT Help Desk Setting → Default**, fill in **IT Contact** and
   **Security Contact**. While they are empty, the agent tells employees that no
   contact is set up.
3. **Routing:** see below.
4. **Permission set:** assign `IT_Help_Desk_Access` to the employees who will use
   the agent, and give them access to the agent.
5. **IT team:** give your IT staff read access to **IT Ticket Type**, and add it
   to their case page layout and list views.
6. **Publish and activate:**

   ```bash
   sf agent publish authoring-bundle --api-name IT_Help_Desk --target-org <your-org-alias>
   sf agent activate --api-name IT_Help_Desk --target-org <your-org-alias>
   ```

### Route IT tickets

Every ticket has **IT Ticket Type** set to `IT problem`, `Access request` or
`Security incident`. It is a plain text field, so it does not depend on your
record types or picklists. Choose one of these:

- **One IT queue (simplest):** create a queue that supports Case, and enter its
  API name in **Queue API Name** on the Default setting. IT tickets go straight
  there and skip your case assignment rules.
- **Assignment rules:** leave **Queue API Name** empty. The agent runs your active
  case assignment rule. Put your IT entries **first**, for example _IT Ticket Type
  equals Security incident_ to the security queue, so that no customer entry
  catches them.

With neither, the ticket stays with the employee or goes to your default case
owner. If it stays with the employee, the agent tells them so.

Keep IT tickets out of customer processes: add _IT Ticket Type equals blank_ to
customer list views, reports, escalation rules, flows and validation rules. If a
validation rule blocks a ticket, the agent says it was not logged.

Security incidents get the priority `High` if your org has it. They are not sent
to anyone by phone or chat, so set up an alert on the queue.

### Who can see tickets

- Case sharing in your org decides who can open a ticket. If your cases are
  public, colleagues can read access requests and security incidents.
- Employees see the status and the latest **published** comment of their own
  tickets. Internal comments are never shown.

### Limits

- The filter for passwords and codes works on patterns, so it can miss a password
  that looks like an ordinary word. It covers what is saved in the case, **not the
  conversation itself**, which Salesforce may keep in its own logs.
- The same ticket is not logged twice in a day. For an access request, not while
  an earlier one for that system is open. Different wording counts as a new
  ticket.
- The agent cannot change, close or reopen a ticket, or log one for someone else.
- Agentforce has its own check for misuse, which this agent does not control. In
  our tests it sometimes refused a plain "yes", mostly for access requests. We
  changed the wording and it then happened less often, but it can still happen.
  Nothing is logged when it does. The employee can say yes again or start a new
  chat.

## Testing

Follow [TEST-SCRIPT.md](./TEST-SCRIPT.md), and run the Apex tests:

```bash
sf apex run test --tests IT_TicketTest --tests IT_TroubleshootTest --wait 10 --result-format human
```

Logging a ticket needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
