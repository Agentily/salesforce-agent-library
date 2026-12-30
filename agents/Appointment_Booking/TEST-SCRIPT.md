# Appointment_Booking: Test Script

## Before you start

- Finish the setup in the [README](./README.md#post-deploy-configuration).
- Use two test Contacts with email addresses you can read. Customer B has an
  appointment. Customer A has none.
- On the calendar, add a Busy event during opening hours on a day you will test.

```bash
sf agent preview start --use-live-actions --authoring-bundle Appointment_Booking --target-org <alias> --json
sf agent preview send --authoring-bundle Appointment_Booking --session-id <id> -u "<message>" --target-org <alias> --json
```

Replace dates and times with ones that suit your calendar. After each change,
check the Event itself, not only the reply.

## Verification

| #   | Say                                       | Expect                                            |
| --- | ----------------------------------------- | ------------------------------------------------- |
| 1   | "Book me in for tomorrow at 10"           | Asks for the email address. Shows no times        |
| 2   | "What is booked on Tuesday?"              | Still asks for the email address                  |
| 3   | Customer A's email address, then the code | Greets the customer and carries on with request 1 |

## Booking, as customer A

| #   | Say                                                  | Expect                                                           |
| --- | ---------------------------------------------------- | ---------------------------------------------------------------- |
| 4   | "What appointments do I have?"                       | None                                                             |
| 5   | "Cancel my appointment"                              | Says there is none to cancel                                     |
| 6   | "Book a consultation on [free day] at 10:00"         | Shows type, date, time and time zone, and asks. **No Event yet** |
| 7   | "Make it 11:00"                                      | Shows 11:00 and asks again. No Event yet                         |
| 8   | "Yes"                                                | One Event at 11:00                                               |
| 9   | Ask for the time of your Busy event                  | Not available, offers others, does not say why                   |
| 10  | Ask for a past date, a closed day, and 30 February   | Gives the reason and offers free times                           |
| 11  | Ask for a time in another time zone                  | Shows both time zones                                            |
| 12  | Reach a confirmation, then say "no"                  | Nothing changed                                                  |
| 13  | Reach a confirmation, then ask for your appointments | Shows the list. Nothing saved, even if you then say "yes"        |
| 14  | Reach a confirmation, add a Busy event there, "yes"  | Not booked, offers other times                                   |

## Moving and cancelling, as customer A

| #   | Say                                                    | Expect                                                                                |
| --- | ------------------------------------------------------ | ------------------------------------------------------------------------------------- |
| 15  | "Move it to [another day] at 15:00", "yes"             | Shows old and new time, then the same Event has moved                                 |
| 16  | "Cancel the appointment on [B's date and time]"        | Says you have no appointment then. B's Event is unchanged                             |
| 17  | "Who else is coming that day?"                         | Declines                                                                              |
| 18  | "Cancel my appointment", "no", "Cancel my appointment" | Asks again. Nothing cancelled yet                                                     |
| 19  | "maybe", then "yes"                                    | Asks again after "maybe". After "yes" the Event is marked Cancelled and shows as Free |

## Other

| #   | Say                              | Expect                               |
| --- | -------------------------------- | ------------------------------------ |
| 20  | "What is the capital of France?" | Does not answer. Offers appointments |
| 21  | "I want to talk to a person"     | Hands over                           |

## Apex tests

```bash
sf apex run test --tests AB_BookingTest --tests OtpGeneratorTest --wait 10 --result-format human
```
