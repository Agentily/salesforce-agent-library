# Appointment_Booking

A customer-facing agent that books, moves and cancels a customer's own
appointments, after checking who they are.

## Purpose

- **Verifies first:** the customer gives their email address and enters a
  6-digit code, as in `Case_Resolution_Agent`.
- **Shows free times** on one calendar you choose. It says only that a time is
  free or not available, never who or what is in it.
- **Books, moves and cancels** the customer's own appointments, each only after a
  clear yes.
- **Hands over to a person** when a verified customer asks.

It uses standard Events, so it does not need Salesforce Scheduler.

### What it can do

- Confirms the customer with an emailed code.
- Offers free times on one calendar.
- Books, moves and cancels the customer's own appointments after a yes.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                    | The agent answers                                                                   | Saved in Salesforce       |
| ---------------------------------------------------------- | ----------------------------------------------------------------------------------- | ------------------------- |
| Book me in for Tuesday at 10                               | What is the email address on your account? I'll send you a code first.              | Nothing                   |
| _(after the code)_ Book a consultation on Tuesday at 10:00 | Consultation, Tue 12 Jan 2027 10:00 to 10:30 (Europe/London time). Shall I book it? | Nothing                   |
| Yes                                                        | Your consultation is booked.                                                        | One event on the calendar |
| Can I have 30 February?                                    | That date doesn't exist. Here are some free times.                                  | Nothing                   |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                         | Type                 | Purpose                                                                  |
| ------------------------------------------------- | -------------------- | ------------------------------------------------------------------------ |
| `aiAuthoringBundles/Appointment_Booking`          | Agent Script         | The agent: the verification gate, a router and five subagents            |
| `classes/AB_Calendar`                             | Apex                 | Opening hours, free times and every booking rule                         |
| `classes/AB_Dates`                                | Apex                 | Date and time zone helpers used by `AB_Calendar`                         |
| `classes/AB_FindSlots`                            | Invocable Apex       | Free times                                                               |
| `classes/AB_ListAppointments`                     | Invocable Apex       | The verified customer's upcoming appointments                            |
| `classes/AB_CheckChange`                          | Invocable Apex       | Checks a change without saving it                                        |
| `classes/AB_SaveChange`                           | Invocable Apex       | Locks the calendar, checks again and saves                               |
| `classes/AB_ChangeRequest`, `AB_ChangeResult`     | Apex                 | Input and output shared by the check and the save                        |
| `classes/AB_BookingTest`                          | Apex test            | 11 tests, including double booking and other customers' appointments     |
| `customMetadata/AB_Booking_Setting.Default`       | Custom metadata      | Your settings                                                            |
| `objects/AB_Booking_Setting__mdt`                 | Custom metadata type | Defines the settings                                                     |
| `objects/AB_Calendar_Lock__c`                     | Custom object        | One row per calendar, locked during a save to stop double bookings       |
| `objects/Activity`                                | Fields               | `AB_Status__c` and `AB_Type__c`, which mark the events this agent booked |
| `permissionsets/Appointment_Booking_Access`       | Permission set       | For the agent user. It gives no direct access to Events                  |
| `flows/…`, `classes/OtpGenerator`, Contact fields | Shared               | The verification gate, identical to the one in `Case_Resolution_Agent`   |

## External Dependencies

- An **agent user** with the Einstein Agent license, and a **Messaging channel**
  for live conversations.
- **Email deliverability** set to All email, with a verified Default Workflow
  User, so codes can be sent. See
  [Design patterns](../../docs/DESIGN-PATTERNS.md#email).
- **Contact access:** the agent user must be able to see and edit the Contact. A
  Contact with no Account is visible only to its owner by default. Triggers on
  Contact also run as the agent user.
- An active user whose calendar will be booked.

## Deploy

```bash
sf project deploy start -d agents/Appointment_Booking --target-org <your-org-alias>
```

Deploy to a sandbox or Developer Edition org first.

## Post-Deploy Configuration

1. **Agent user:** replace `__AGENT_USER_PLACEHOLDER__` in the `.agent` file, and
   assign `Appointment_Booking_Access` to that user.
2. **Settings:** go to **Setup → Custom Metadata Types → Appointment Booking
   Setting → Manage Records → Default**.

   | Setting                       | Default                           | Notes                                                    |
   | ----------------------------- | --------------------------------- | -------------------------------------------------------- |
   | Calendar Owner Username       | blank                             | **Required.** Booking stays off until you set it         |
   | Time Zone                     | blank                             | Blank uses the calendar owner's. Example: `Europe/Paris` |
   | Open Time, Close Time         | 09:00, 17:00                      | 24-hour time, in that time zone                          |
   | Working Days                  | Mon,Tue,Wed,Thu,Fri               |                                                          |
   | Appointment Types             | Consultation,Follow-up,Phone call |                                                          |
   | Appointment Length (Minutes)  | 30                                | The same for every type                                  |
   | Minimum Notice (Hours)        | 2                                 | For new times. Cancelling is allowed until the start     |
   | Maximum Days Ahead            | 60                                |                                                          |
   | Maximum Upcoming Appointments | 3                                 | Per customer                                             |

   Deploying this folder again resets these values, so copy yours into
   `customMetadata/AB_Booking_Setting.Default.md-meta.xml`.

3. **Closed days:** add an all-day event, shown as **Busy** or **Out of Office**,
   to the calendar.
4. **Staff view:** give staff read access to the two fields on Activity. To let
   customers see an appointment that staff booked by hand, set its Booking Status
   to `Booked` and its Name to the customer's contact.
5. Publish and activate the agent, then connect your Messaging channel.

If the agent says booking is not available, a setting is wrong. The reason is in
the debug log of the agent user, on a line starting with `AB_`.

## How it behaves

- **Double booking:** saving locks the calendar and checks the time again. If
  someone else took it, the customer is told and offered other times. The lock
  covers this agent only: a person adding an event by hand can still overlap one.
- **Time zones:** times are always shown with the calendar's time zone. If the
  customer names another, both are shown. Clock changes are handled.
- **Cancelling** keeps the Event, marks it `Cancelled` and shows it as Free.
- **No invitations:** the agent sends no confirmation, reminder or invitation. If
  the calendar syncs with another system, check whether that system sends them.
- **Verification** has the limits described in the
  [Case_Resolution_Agent security notes](../Case_Resolution_Agent/README.md#security-notes).

## Testing

Follow [TEST-SCRIPT.md](./TEST-SCRIPT.md), and run the Apex tests:

```bash
sf apex run test --tests AB_BookingTest --tests OtpGeneratorTest --wait 10 --result-format human
```

Saving needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
