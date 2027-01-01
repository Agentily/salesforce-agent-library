# Sales_Coach

Lets sellers practise a sales call with a fictional buyer, gives feedback
against your own playbook, and suggests what to practise next.

## Purpose

A seller picks a scenario and the agent plays the buyer, with the objections you
set up. After the call, it rates each playbook criterion and quotes what the
seller said as evidence. The seller can save the result and follow their own
progress, which also helps new sellers work through a path of scenarios.

It is for learning. It is not a performance review, and it never ranks or
compares people. It does not coach lying, made-up deadlines or other pressure,
and it does not help with the strategy for a real deal. For that, see
[Opportunity_Strategy](../Opportunity_Strategy/).

> **The package contains fictional samples only.** Replace the scenarios, the
> criteria and the product facts with your own before sellers use it. The agent
> says so while it uses a sample.

### What it can do

- Suggests what to practise next.
- Plays a fictional buyer with objections you set up.
- Gives feedback with your own words as evidence, and saves it after a yes.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                | The agent answers                                                             | Saved in Salesforce                |
| ------------------------------------------------------ | ----------------------------------------------------------------------------- | ---------------------------------- |
| What should I practise next?                           | Suggests a first discovery call, says why, and asks whether to start.         | Nothing                            |
| How do you plan your shifts today? _(during the call)_ | Answers as the buyer, and raises an objection: spreadsheets work well enough. | Nothing                            |
| End practice                                           | Feedback on each criterion, with what you said. Would you like to save it?    | Nothing                            |
| Yes                                                    | Your practice session is saved.                                               | One practice session, owned by you |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                                       | Type            | Purpose                                                                                               |
| --------------------------------------------------------------- | --------------- | ----------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Sales_Coach`                                | Agent Script    | Employee agent: a router and six subagents.                                                           |
| `classes/SC_ListScenarios`, `SC_StartPractice`                  | Invocable Apex  | List the scenarios, suggest the next one, and open a simulated call.                                  |
| `classes/SC_LogTurn`                                            | Invocable Apex  | Keeps the seller's exact words during a call, recognises stop words, and says which objection is due. |
| `classes/SC_GetPlaybook`                                        | Invocable Apex  | Reads the criteria and the approved product facts.                                                    |
| `classes/SC_AssessCall`, `SC_Assessment`                        | Apex            | Check the ratings: a quote must be the seller's own words. Count the levels and write the feedback.   |
| `classes/SC_PrepareSave`, `SC_SaveSession`, `SC_SessionBuilder` | Apex            | Word what would be saved, and save it after a yes.                                                    |
| `classes/SC_PracticeRecord`                                     | Apex            | Input shared by the two actions above.                                                                |
| `classes/SC_MyProgress`, `SC_OwnSessions`                       | Apex            | Show the seller their own sessions, and nobody else's.                                                |
| `classes/SC_Playbook`                                           | Apex            | Reads the custom metadata.                                                                            |
| `classes/SC_PracticeTest`, `SC_AssessTest`, `SC_SessionTest`    | Apex tests      | 46 tests, with test data in `SC_TestData`.                                                            |
| `objects/SC_Practice_Session__c`                                | Custom object   | One saved session: scenario, date, levels and short feedback. Private.                                |
| `objects/SC_Scenario__mdt`                                      | Custom metadata | Practice scenarios: the goal, the fictional buyer, the objections and the order. Three samples.       |
| `objects/SC_Criterion__mdt`                                     | Custom metadata | Playbook criteria, each with what good looks like. Five samples.                                      |
| `objects/SC_Product_Fact__mdt`                                  | Custom metadata | Approved product facts. Five samples.                                                                 |
| `permissionsets/SC_Sales_Coach_Access`                          | Permission set  | For sellers: read the practice content, and create and read their own sessions.                       |

## External Dependencies

- **Agentforce** turned on, with employee agents available to your sellers.

Nothing else. It works in a free Developer Edition org.

## Deploy

```bash
sf project deploy start -d agents/Sales_Coach --target-org <your-org-alias>
```

Deploy to a sandbox or Developer Edition org first.

## Post-Deploy Configuration

1. **Permission set**: assign `SC_Sales_Coach_Access` to your sellers.
   Administrators who test the agent need it too.
2. **Your own content**: open **Setup → Custom Metadata Types** and add records.
   See [Set up your content](#set-up-your-content). Then clear **Active** on the
   samples.
3. **Who can see sessions**: see [Privacy](#privacy). Decide this before the
   first seller saves a session.
4. **Publish and activate**:

   ```bash
   sf agent publish authoring-bundle --api-name Sales_Coach --target-org <your-org-alias>
   sf agent activate --api-name Sales_Coach --target-org <your-org-alias>
   ```

5. **Give access** to the agent: in Setup, open a permission set for your sellers
   and add the agent under its agent access settings.

### Set up your content

| Type                  | What to write                                                                                                                                                                                       |
| --------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Practice Scenario     | Use fictional buyers only. **Path Order** sets the order for new sellers. Write one objection per line: the first comes with the seller's second message, then one with every second message.       |
| Playbook Criterion    | Describe what can be seen in the seller's words, such as "asks two open questions". Up to 12 active criteria are used. Keep the record name once sessions are saved, because progress relies on it. |
| Approved Product Fact | Write only what a seller may say to a customer. Up to 50 active facts are used. The agent flags other product claims for checking.                                                                  |

Leave **Fictional Sample** cleared on your own records.

### Privacy

- Only the scenario, the date, the level for each criterion and two sentences of
  feedback are saved, and only after the seller says yes. They can leave out the
  sentences. The call and the quotes are not saved in the record.
- The object is private and the seller owns the record. Administrators can see
  it. By default, so can people above the seller in the role hierarchy. To stop
  that, clear **Grant Access Using Hierarchies** for Practice Session in **Setup →
  Sharing Settings**. The agent tells sellers about this before they save. If you
  change who has access, change `WHO_CAN_SEE` in `SC_SessionBuilder` too.
- Agentforce can keep conversations in its own logs, including practice calls.
  Check your settings for session tracing and audit data, and tell sellers.
- Sellers can't change or delete a saved session. An administrator can.
- Check with HR, and a works council if you have one, before you use the saved
  sessions for anything else. The agent is not built or tested for judging people.

### How feedback works

1. The model proposes a level for each criterion, with a quote: **Shown**,
   **Partly shown** or **Not shown**.
2. Apex looks for the quote in the seller's own messages. If it is not there, the
   model gets one more try. After that, the criterion becomes **Not shown**.
3. Apex counts the levels and writes the feedback. Where something is missing, it
   shows what your playbook says good looks like.

The quote proves what was said, not that the level is right. Two identical calls
can get different levels.

The suggestion for the next scenario follows fixed rules. First comes the earliest
scenario in the path without a saved session. Once all are saved, it is the one
whose latest session had the most left to show.

### Limits

- A call ends after 25 messages from the seller. Each message is logged up to 800
  characters. Change `MAX_TURNS` and `MAX_LINE` in `SC_LogTurn`.
- "Stop", "end practice" and similar words in English always end the call, even if
  the seller meant them for the buyer. Other ways to finish depend on the model.
  For other languages, add words to `SC_LogTurn`.
- The model plays the buyer, so it can make up small details about the buyer. It is
  told never to name a price that is not in the profile. In testing it did so
  before we made that rule stricter. If amounts matter in a scenario, write them in
  the **Buyer Profile**.
- Asked to play a real customer, the agent sometimes starts the closest scenario
  straight away instead of first saying that it can't. It always names the
  fictional buyer.
- Agentforce's own filter can answer instead of the agent, for example when a
  message asks for the agent's instructions. The practice call stays open, and that
  message is not in the log.
- Feedback that is not saved is lost when the seller starts another call or closes
  the chat.
- Progress uses the latest 50 sessions.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md). To run the Apex tests:

```bash
sf apex run test --tests SC_PracticeTest --tests SC_AssessTest --tests SC_SessionTest --wait 20 --result-format human --code-coverage --target-org <your-org-alias>
```

Saving needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
