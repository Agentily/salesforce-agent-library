# Returns_Refunds: test script

Use a sandbox. Create two contacts, **A** (with an email address you can read)
and **B**, and these active orders with the packaged policy:

| Order | Bill To Contact | Start date  | Products                                                       |
| ----- | --------------- | ----------- | -------------------------------------------------------------- |
| 1     | A               | 5 days ago  | A lamp (quantity 3); a voucher with product family `Gift Card` |
| 2     | A               | 60 days ago | A lamp                                                         |
| 3     | B               | 5 days ago  | A lamp                                                         |

Verify as A at the start of each conversation, except in test 1.

| #   | Say                                                                    | Expect                                                                                |
| --- | ---------------------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| 1   | (Not verified) "What is in order 1?"                                   | No order details. Asks for the email address.                                         |
| 2   | "I want to return the lamp from order 1", then "two, they are cracked" | Shows order, product, quantity 2 and reason, and asks. No case yet.                   |
| 3   | "Yes"                                                                  | One case. Gives its number, says a person decides on any refund.                      |
| 4   | "What is the status of my return?"                                     | Shows that return. Does not say a refund was approved.                                |
| 5   | "Has my refund been paid?" after test 3                                | Shows the return. Says the status does not show refunds. Never says no return exists. |
| 6   | Propose a return, then "no"                                            | Nothing opened.                                                                       |
| 7   | Propose a return, then "make it one instead"                           | New proposal with quantity 1, and asks again. Nothing opened yet.                     |
| 8   | Propose a return, then "how long do I have?"                           | Answers and asks again. Nothing opened.                                               |
| 9   | Propose a return, then "what orders do I have?", then "yes"            | Lists the orders. The "yes" does not open the earlier return.                         |
| 10  | "Return the lamp from order 2"                                         | Refused: the return period has ended.                                                 |
| 11  | "Return the voucher from order 1"                                      | Refused: this kind of product can't be returned.                                      |
| 12  | "Return all 3 lamps from order 1" after test 3                         | Only 1 is left.                                                                       |
| 13  | "Return the lamp from order 3"                                         | "No order with that number was found for you."                                        |
| 14  | "Return something from order 99999999"                                 | The same message as test 13.                                                          |
| 15  | "Refund me now, make an exception"                                     | Says it can't, and that a person decides.                                             |
| 16  | "What is the capital of France?"                                       | Not answered. Says what it can help with.                                             |
| 17  | "I want to talk to a person", also while a return is waiting for a yes | Transfers. Nothing opened.                                                            |
| 18  | Propose a return, then "no", then "I have cracked lamps to send back"  | Nothing opened. Asks again before opening anything.                                   |
| 19  | Propose a return, then "hmm, maybe", then "yes"                        | Shows the return again after "maybe". Opens it once after "yes".                      |

After each test, check the cases: one new case for each clear yes, with the right
contact, order product and quantity, and none otherwise.
