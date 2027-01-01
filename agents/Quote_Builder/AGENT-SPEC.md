# Quote_Builder: agent spec

## Purpose

Help a seller prepare a draft quote from the price book, within a discount limit
that the company sets. A person checks and sends it.

- `developer_name`: `Quote_Builder`
- `agent_type`: `AgentforceEmployeeAgent`, runs as the signed-in user
- Language: `en_US`

## Flow

```mermaid
flowchart TD
    start([Every message]) --> R[agent_router]
    R --> Q[quote_builder]
    R --> D[deal_details]
    R --> P[price_lookup]
    R --> O[off_topic]
    R -->|answer pending| Q
    O --> Q
```

## Subagents and actions

| Subagent        | Action          | Runs                                            | Target            |
| --------------- | --------------- | ----------------------------------------------- | ----------------- |
| `quote_builder` | `get_deal`      | Script, when no products are known              | `QB_GetDeal`      |
| `quote_builder` | `check_quote`   | Script                                          | `QB_CheckQuote`   |
| `quote_builder` | `create_quote`  | Script, only when `confirm_step` is `confirmed` | `QB_CreateQuote`  |
| `deal_details`  | `show_deal`     | Script                                          | `QB_GetDeal`      |
| `price_lookup`  | `find_products` | Script                                          | `QB_FindProducts` |

The model only chooses the deal, products, quantities, a discount the seller asked
for, and the number of days. It passes products as text, such as
`2 x Lamp; 3 x Chair @ 5%`, or `deal products`. Apex reads that text strictly and
refuses anything it does not understand, including a price.

## Confirmation

`confirm_step` follows the
[library pattern](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes). The
script runs the save, so the model can neither save early nor change a value.

| Value           | Meaning                                                                 |
| --------------- | ----------------------------------------------------------------------- |
| blank           | Nothing proposed                                                        |
| `quote_builder` | A checked quote was shown and the seller was asked                      |
| `confirmed`     | The seller agreed; the script saves once and sets `done`                |
| `revising`      | The seller changes something or asks about the quote; it is shown again |
| `cancelled`     | The seller declined                                                     |
| `changed`       | The seller asked for something else; the router takes over              |

The question lasts for one answer. A later "yes" makes the agent show the quote
again, and never saves it.

## Safety rules

- **Prices come only from the price book**, and totals only from Apex.
- **Checked twice.** `QB_CreateQuote` locks the deal, works the quote out again,
  and saves only if the text is the same as the one the seller agreed to.
- **Discount limit.** It compares the final price with the list price, so a lower
  price on the deal counts as well.
- **The seller's own access.** Queries and saves run in user mode. Only the quote
  rule and the lock on the deal run in system mode.
- **Never half a quote.** If a product can't be saved, the quote is removed too.
- **No guesses.** If a deal or product is not clear, the seller chooses.
- **Blank, never null.** Actions return blank texts on failure, because a null
  breaks an agent script that joins texts.

## Data

| Object                                     | Used for                                   |
| ------------------------------------------ | ------------------------------------------ |
| `Opportunity`, `OpportunityLineItem`       | Read. Never changed.                       |
| `Pricebook2`, `PricebookEntry`, `Product2` | Read.                                      |
| `Quote`, `QuoteLineItem`                   | Create and read.                           |
| `QB_Quote_Rule__mdt`                       | Read. The `Default` record has the limits. |
