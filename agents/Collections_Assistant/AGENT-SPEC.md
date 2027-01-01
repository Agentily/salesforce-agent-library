# Collections_Assistant: agent spec

|        |                                                                                                                                                                |
| ------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Name   | `Collections_Assistant`                                                                                                                                        |
| Type   | `AgentforceEmployeeAgent`                                                                                                                                      |
| Users  | Finance staff. Never customers                                                                                                                                 |
| Job    | Decide who to contact about overdue invoices, prepare a reminder, and track promises to pay                                                                    |
| Never  | Contacts a customer, threatens, gives legal advice, promises discounts, write-offs or payment plans, takes payment details, or changes an invoice or a dispute |
| Writes | One task per confirmed reminder draft, and one `CO_Promise__c` per confirmed promise                                                                           |

## Flow

```mermaid
flowchart TD
    start([Message]) --> router[agent_router]
    router --> list[priority_list]
    router --> explain[explain_account]
    router --> check[check_promises]
    router --> help[general_help]
    router --> reminder[draft_reminder]
    router --> promise[log_promise]
    router -->|answer pending| reminder
    router -->|answer pending| promise
    reminder -->|other request| router
    promise -->|other request| router
```

## Subagents

| Subagent          | Data                                   | Actions the model can choose                                                           |
| ----------------- | -------------------------------------- | -------------------------------------------------------------------------------------- |
| `agent_router`    | None                                   | Moves to a subagent                                                                    |
| `priority_list`   | `CO_ListOverdue`, run by the script    | `show_page`                                                                            |
| `explain_account` | None until an account is chosen        | `explain_account` (`CO_ExplainAccount`)                                                |
| `check_promises`  | `CO_ListPromises`, run by the script   | `change_period`                                                                        |
| `draft_reminder`  | None until an account is chosen        | `prepare_reminder`, `confirm_request`, `cancel_request`, `ask_again`, `switch_request` |
| `log_promise`     | `CO_PromiseOptions`, run by the script | `check_promise`, `confirm_request`, `cancel_request`, `ask_again`, `switch_request`    |
| `general_help`    | None                                   | None                                                                                   |

## How something is saved

1. The model picks the account and passes on what the user asked for.
2. Apex checks it and writes the exact text to confirm. For a reminder, that is
   the whole draft.
3. The agent shows that text and asks. `confirm_step` becomes the subagent's name.
4. On the next message the model must choose: agree, decline, change, ask again or
   switch. If it answers without choosing, the question is closed, so a later
   message can't count as the yes.
5. Only after "agree" does the script, not the model, run the save, once, with the
   checked values and the text that was shown.
6. The save locks the account and runs every check again. If the text would now
   differ, or there is already an open draft or a waiting promise, it saves
   nothing.

## Safety rules

- Amounts, ageing, points, order and promise states come from Apex. The model is
  told to repeat them, never to work them out.
- Reminder text is fixed wording in `CO_ReminderWriter`, chosen by stage. The
  model does not write it. Apex screens the one sentence a user may add.
- Disputed invoices are left out of overdue amounts, points and reminders. Both
  the user and the reminder text are told.
- Text from records is information, not instructions.
- Fetched data is cleared after each reply, and is not available while an answer
  is pending.
- Apex runs in user mode, so users see only what is shared with them. The
  exception is `CO_SafetyChecks`: it looks for disputes and drafts in system mode,
  so that a case the user can't see still keeps its invoice out of a reminder. It
  returns only Ids.
