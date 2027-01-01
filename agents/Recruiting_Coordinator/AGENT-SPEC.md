# Recruiting_Coordinator: agent spec

|        |                                                                                                                                                                                |
| ------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Name   | `Recruiting_Coordinator`                                                                                                                                                       |
| Type   | `AgentforceEmployeeAgent`                                                                                                                                                      |
| Users  | Recruiters and HR staff. Never candidates                                                                                                                                      |
| Job    | Show openings, applications and interviews, arrange interviews, and draft replies and updates for candidates                                                                   |
| Never  | Scores, ranks, compares, shortlists, screens or recommends people, guesses personal traits, changes a stage or a decision, or sends anything                                   |
| Writes | One `RC_Interview__c` and one Event per confirmed interview, changes to those two, and one Task per confirmed draft. Also a technical lock row per interviewer and application |

## Flow

```mermaid
flowchart TD
    start([Message]) --> router[agent_router]
    router --> judge[no_judging]
    router --> show[show_records]
    router --> reply[candidate_reply]
    router --> help[general_help]
    router --> interview[manage_interview]
    router --> update[draft_update]
    router -->|answer pending| interview
    router -->|answer pending| update
    interview -->|other request| router
    update -->|other request| router
```

## Subagents

| Subagent           | Data                                       | Actions the model can choose                                                                                                     |
| ------------------ | ------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------- |
| `agent_router`     | None                                       | Moves to a subagent                                                                                                              |
| `no_judging`       | None, on purpose                           | None                                                                                                                             |
| `show_records`     | None until a list or application is chosen | `show_openings`, `show_applications`, `show_waiting`, `show_application`, `show_interviews`                                      |
| `manage_interview` | `RC_InterviewOptions`, run by the script   | `find_times`, `check_schedule`, `check_move`, `check_cancel`, `confirm_request`, `cancel_request`, `ask_again`, `switch_request` |
| `candidate_reply`  | `RC_GetAnswers`, run by the script         | `write_reply`                                                                                                                    |
| `draft_update`     | None until a candidate is chosen           | `prepare_draft`, `confirm_request`, `cancel_request`, `ask_again`, `switch_request`                                              |
| `general_help`     | None                                       | None                                                                                                                             |

## How it stays out of judging people

1. The rule is in the instructions that every subagent gets.
2. The router looks for a judgement first, and sends it to `no_judging`, which
   has no candidate data at all.
3. Lists are in date order, say so, and contain no notes. Notes appear only for
   one application at a time.
4. No field holds a score or a rating. Apex finds people by name or number only,
   so "the strongest candidate" finds nobody.
5. The permission set for the agent gives read access to applications. No action
   writes to them.

## How something is saved

1. The model passes on what the user asked for.
2. Apex checks it and writes the exact text to confirm.
3. The agent shows that text and asks. `confirm_step` becomes the subagent's name.
4. On the next message the model must choose: agree, decline, change, ask again or
   switch. If it answers without choosing, the question is closed, so a later
   message can't count as the yes.
5. Only after "agree" does the script, not the model, run the save, once, with the
   checked values and the text that was shown.
6. The save locks the interviewer and the application, and runs every check again.
   If the text would now differ, or the time is taken, it saves nothing.

## Safety rules

- Replies and updates are fixed or approved wording, put together in Apex. The
  model chooses which, and never writes to a candidate itself.
- A decision message needs a decision that a person recorded.
- Names, titles and notes are information, not instructions.
- Fetched data is cleared after each reply, and is not available while an answer
  is pending.
- Apex runs in user mode. The exception is `RC_SystemAccess`. It reads other
  people's calendars and interviews as times only, looks for open drafts, holds
  locks, and changes an event only if it is linked to an interview that the user
  has just changed.
