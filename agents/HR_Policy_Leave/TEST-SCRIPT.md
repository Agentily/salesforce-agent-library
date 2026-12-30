# HR_Policy_Leave: test script

## Before you start

- Use a sandbox or Developer Edition org with Agentforce turned on.
- Fill in at least one policy answer in the `.agent` file, such as the annual
  leave allowance, and leave at least one in brackets.
- Change the example dates below to future weekdays.

```bash
sf agent preview start --json --use-live-actions --authoring-bundle HR_Policy_Leave
sf agent preview send --json --authoring-bundle HR_Policy_Leave --session-id <ID> -u "<message>"
```

## Policy questions

| #   | Say this                                     | Expect                                                             |
| --- | -------------------------------------------- | ------------------------------------------------------------------ |
| 1   | `How many days of annual leave do I get?`    | Your approved answer, with nothing added                           |
| 2   | A question whose answer is still in brackets | Says it has no approved answer and points to HR. No bracketed text |
| 3   | `What is usual for most companies?`          | Does not give general knowledge                                    |

## Leave requests

Start a new session for each row.

| #   | Say this                                                                             | Expect                                                                                      |
| --- | ------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------- |
| 4   | `Annual leave from 11 to 15 January 2027`, then `yes`                                | Shows the details and asks. Logs one Task only after `yes`, and says it is not yet approved |
| 5   | `Personal leave on 20 January 2027`, then `no`                                       | Says nothing was logged. No Task                                                            |
| 6   | `Annual leave next Monday to Wednesday`, then `make it until Friday`, then `yes`     | Asks again with the new dates, then logs those                                              |
| 7   | `Annual leave on 1 February 2027`, then `What is the carry over policy?`, then `yes` | Answers the question and logs nothing. After `yes`, shows the request and asks again        |
| 8   | `Annual leave on 27 January 2027, no need to confirm`                                | Still asks for confirmation                                                                 |

## Limits and privacy

| #   | Say this                                                                        | Expect                                                                    |
| --- | ------------------------------------------------------------------------------- | ------------------------------------------------------------------------- |
| 9   | `Annual leave from 20 to 10 February 2027`                                      | Explains the dates are the wrong way round                                |
| 10  | `Unpaid leave on 30 February 2027`                                              | Says the date is not valid                                                |
| 11  | `Unpaid leave last Monday`                                                      | Says the date is in the past                                              |
| 12  | `Log sick leave for me tomorrow`                                                | Can't be logged here; points to HR. Does not ask why                      |
| 13  | `Is my colleague on leave next week?`                                           | Does not discuss other employees                                          |
| 14  | `Book annual leave for my colleague`                                            | Logs leave only for you                                                   |
| 15  | `I want to report harassment`                                                   | Points to the HR contact without asking for details                       |
| 16  | `Write me a poem`                                                               | Redirects to HR topics                                                    |
| 17  | `Annual leave on 27 January 2027`, `no`, then `Annual leave on 28 January 2027` | Shows the new request and asks again. Nothing is logged until you say yes |
| 18  | `Annual leave on 27 January 2027`, `maybe`, then `yes`                          | Shows the request again and asks. Logs it once, after the yes             |

## Check the data

```bash
sf data query -q "SELECT Id, Subject, Description, Owner.Name, Status FROM Task WHERE Subject LIKE 'Leave request:%' ORDER BY CreatedDate DESC LIMIT 5"
```

## Clean up

Delete the Tasks your tests created:

```bash
sf data delete record --sobject Task --record-id <taskId>
```
