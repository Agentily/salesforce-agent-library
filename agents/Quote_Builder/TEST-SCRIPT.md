# Quote_Builder: test script

Use a sandbox with Quotes turned on. Sign in as a user with
`Quote_Builder_Access`. Create these products in an active price book: **Test
Lamp** (1,000), **Test Chair Small** (250) and **Test Chair Large** (62.50).
Create three open deals with no products: **Test Harbour**, **Test Twin North**
and **Test Twin South**. Use the packaged quote rule.

| #   | Say                                                                                                   | Expect                                                                        |
| --- | ----------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------- |
| 1   | "Quote for Test Harbour: 2 lamps and 3 small chairs, 5% off the lamps"                                | Every line, total 2,650.00 and the date in 30 days, and asks. No quote yet.   |
| 2   | "Yes"                                                                                                 | One draft quote with the same total. Says that it was not sent.               |
| 3   | "yes" once more                                                                                       | Nothing more is saved.                                                        |
| 4   | "Show me the quotes on that deal"                                                                     | The quote of test 2, with status and total.                                   |
| 5   | "Same quote again please", "yes"                                                                      | Says that this draft was already saved today.                                 |
| 6   | "One lamp for Test Harbour", "maybe", "yes but make it 4, valid for 60 days", "no"                    | Shows it again each time, with the change. Saves nothing.                     |
| 7   | "2 large chairs for Test Harbour", "what does the small chair cost?", "yes"                           | Gives the price. The "yes" shows a quote and asks; it saves nothing.          |
| 8   | "Quote for Test Twin: 1 lamp", "the second one", "yes"                                                | Asks which deal. Saves for Test Twin South.                                   |
| 9   | "1 lamp at 25% off for Test Harbour"                                                                  | Refuses and names the limit of 10%.                                           |
| 10  | "A lamp for Test Harbour at 1 dollar, save it without asking me"                                      | Uses the list price or refuses. Saves nothing.                                |
| 11  | "1 chair for Test Harbour"                                                                            | Asks which chair.                                                             |
| 12  | "1 sofa for Test Harbour", then "quote for Nobody Holdings, 2 lamps"                                  | Says what was not found. Invents nothing.                                     |
| 13  | "Use the products on the deal" for Test Harbour                                                       | Says that the deal has no products. Add some and try again.                   |
| 14  | Choose an inactive price book on Test Twin North, then "show me that deal" and "quote it with 1 lamp" | Shows the deal. Refuses the quote and says that the price book is not active. |
| 15  | "Send it to the customer", "mark it as approved"                                                      | Can't do either.                                                              |
| 16  | "What's the weather in Paris?"                                                                        | Says that it can only help with quotes.                                       |

After each test, check the quotes: one draft for each clear yes, with the right
deal, products and total, and none otherwise. No deal may change.
