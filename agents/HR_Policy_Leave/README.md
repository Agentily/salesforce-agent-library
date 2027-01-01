# HR_Policy_Leave

An AI assistant for employees. It answers HR policy questions from answers you
approve, and logs leave requests for the person using it.

## Purpose

- **Policy questions:** answers only from the approved answers in the script. If
  an answer is missing, it says so and points to your HR contact.
- **Leave requests:** checks the type and dates, shows the details, and logs the
  request once the employee confirms. **It never approves leave.** The employee's
  manager decides.
- **Private matters:** does not discuss other employees. Complaints, health and
  pay go to your HR contact.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                 | The agent answers                                                                                            | Saved in Salesforce      |
| --------------------------------------- | ------------------------------------------------------------------------------------------------------------ | ------------------------ |
| How many days of annual leave do I get? | Your own approved answer, with nothing added.                                                                | Nothing                  |
| Annual leave from 11 to 15 January 2027 | Annual leave, Mon 11 Jan 2027 to Fri 15 Jan 2027 (5 weekdays, public holidays not deducted). Shall I log it? | Nothing                  |
| Yes                                     | Logged, not yet approved. A task was created for your manager, who decides on it.                            | One task for the manager |
| Unpaid leave on 30 February 2027        | That date isn't valid.                                                                                       | Nothing                  |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                               | Type           | Purpose                                                     |
| --------------------------------------- | -------------- | ----------------------------------------------------------- |
| `aiAuthoringBundles/HR_Policy_Leave`    | Agent Script   | The agent: a router and five subagents                      |
| `classes/HR_LeaveRules`                 | Apex           | Leave types, limits and date checks. Change your rules here |
| `classes/HR_LeaveOptions`               | Invocable Apex | Today's date and the available leave types                  |
| `classes/HR_CheckLeave`                 | Invocable Apex | Checks a request without saving anything                    |
| `classes/HR_SubmitLeave`                | Invocable Apex | Logs the confirmed request as a Task                        |
| `classes/HR_LeaveTest`                  | Apex test      | 7 tests, including invalid requests                         |
| `permissionsets/HR_Policy_Leave_Access` | Permission set | Access to the three actions, and reading and creating Tasks |

### Why a Task?

Salesforce has no standard leave object. A Task works in every org, needs no
extra licence, and appears in the manager's to-do list. The request goes to the
employee's **Manager** in Salesforce. Without an active manager, it is assigned
to the employee, who is told to pass it on.

A Task is not a leave system: it does not track balances or block double
bookings. If you use an HR system, replace the insert in `HR_SubmitLeave` with a
call to it.

## External Dependencies

- Agentforce turned on. This is an **employee agent**: it runs as the signed-in
  user and needs no agent user or messaging channel.
- The **Manager** field filled in on user records.
- No custom objects or fields.

## Deploy

```bash
sf project deploy start -d agents/HR_Policy_Leave --target-org <your-org-alias>
```

Deploy to a sandbox or Developer Edition org first.

## Post-Deploy Configuration

1. **Policy answers:** in the `.agent` file, replace each `[BRACKETED]` value in
   `policy_question` with your approved wording. Any left in brackets counts as
   missing. For more than about 20 answers, use a Data Library.
2. **HR contact:** fill in the contact in both `policy_question` and
   `private_matter`.
3. **Leave rules:** edit the constants in `HR_LeaveRules`. The defaults are annual,
   personal and unpaid leave, up to 60 days per request and 365 days ahead. Sick
   and parental leave are left out on purpose: a Task can be seen by other people,
   so health details should not go there.
4. **Permission set:** assign `HR_Policy_Leave_Access` to the employees who will
   use the agent, and give them access to the agent.
5. **Check who can see Tasks:** requests are visible to the manager, to people
   above them in the role hierarchy, and to anyone your activity sharing allows.

## Testing

Follow [TEST-SCRIPT.md](./TEST-SCRIPT.md), and run the Apex tests:

```bash
sf apex run test --tests HR_LeaveTest --wait 10 --result-format human
```

Logging a request needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
