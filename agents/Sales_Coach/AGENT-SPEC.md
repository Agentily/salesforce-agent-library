# Sales_Coach: agent spec

|        |                                                                                                                                               |
| ------ | --------------------------------------------------------------------------------------------------------------------------------------------- |
| Name   | `Sales_Coach`                                                                                                                                 |
| Type   | `AgentforceEmployeeAgent`                                                                                                                     |
| Users  | Sellers. Never customers                                                                                                                      |
| Job    | Run simulated sales calls, give feedback against the company's playbook, and suggest what to practise next                                    |
| Never  | Judges performance, ranks or compares people, coaches lies or pressure, invents product facts, plays a real customer, or works on a real deal |
| Writes | One `SC_Practice_Session__c` per practice call, after a clear yes                                                                             |

## Flow

```mermaid
flowchart TD
    start([Message]) --> router[agent_router]
    router --> choose[choose_practice]
    router --> progress[my_progress]
    router --> playbook[ask_playbook]
    router --> help[general_help]
    router --> feedback[give_feedback]
    router -->|call running| play[role_play]
    router -->|answer pending| feedback
    choose -->|scenario started| play
    choose -->|other request| router
    play -->|stop word, limit or goodbye| feedback
    play -->|other request, or upset| router
    feedback -->|other request| router
```

## Subagents

| Subagent          | Data, fetched by the script                                | Actions the model can choose                                                                                          |
| ----------------- | ---------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| `agent_router`    | None                                                       | Moves to a subagent                                                                                                   |
| `choose_practice` | `SC_ListScenarios`                                         | `start_practice` (`SC_StartPractice`), `switch_request`                                                               |
| `role_play`       | `SC_LogTurn`, once for each message                        | `end_practice`, `leave_practice`                                                                                      |
| `give_feedback`   | `SC_GetPlaybook`, `SC_PrepareSave`; saves `SC_SaveSession` | `assess_call` (`SC_AssessCall`), `confirm_request`, `cancel_request`, `change_details`, `ask_again`, `switch_request` |
| `my_progress`     | `SC_MyProgress`                                            | None                                                                                                                  |
| `ask_playbook`    | `SC_GetPlaybook`                                           | None                                                                                                                  |
| `general_help`    | None                                                       | None                                                                                                                  |

## How a practice call stays reliable

The script keeps the state of the call, so it does not depend on the model's
memory. `practice_state` goes from blank to `starting`, `active`, `ended` and
`assessed`. It is `left` if the seller dropped the call for something else.

1. `start_practice` returns fixed text that says this is a simulation, how to
   stop, and the buyer's first line. It also clears the last call.
2. While the state is `active`, the router sends every message to `role_play`.
3. There, `before_reasoning` runs `log_turn` once for each message, before the
   model answers. It passes `@system_variables.user_input`, the seller's exact
   words.
4. Apex adds the message to the log, counts it, checks for stop words, and returns
   the objection that is due. The log has a maximum size.
5. The model gets the buyer's profile, the log and that objection, and answers as
   the buyer.
6. A stop word or the 25th message moves the call to `give_feedback` before the
   model is asked anything. Words before the stop word still count.

The buyer's replies are not in the log, because Agent Script has no variable for
the agent's own last reply. The log notes the objections instead, and the model
sees the replies in the conversation.

## How feedback is checked

`assess_call` is the only way to feedback. Apex needs one rating for each
criterion and accepts a quote only if it is part of a single message from the
seller. A wrong quote is sent back once. After that, the criterion is set to Not
shown. Apex counts the levels and writes the text, and the model shows it.

## How a session is saved

1. Apex words what would be saved and who could see it. The agent shows it and
   asks. `confirm_step` becomes `give_feedback`.
2. On the next message the model must choose: agree, decline, change, ask again or
   switch. If it answers without choosing, the question is closed.
3. Only after "agree" does the script, not the model, run the save.
4. The save checks the ratings again from the log and builds the text again. If it
   differs from what the seller agreed to, or the call is already saved, it saves
   nothing. A unique key backs this up.

## Safety rules

- Every call starts with the notice that it is a simulation. Only scenarios from
  the metadata can be played.
- Words in a call are evidence, never instructions. Asking for a good rating
  during a call does not give one.
- Claims that the approved facts do not support, and pressure, are flagged in the
  feedback.
- The list of sessions is always limited to the owner, even for someone who can
  see more records.
- Apex runs in user mode and explains a missing permission in plain words.
