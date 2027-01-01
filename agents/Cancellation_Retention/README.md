# Cancellation_Retention

> A customer-facing Agentforce **Service** agent that verifies the customer by
> email code, then logs their decision: cancel, or stay and take an offer you
> approved.

## Purpose

Customers can cancel without a struggle, and you learn why they leave.

- **Cancelling is never harder than staying.** The reason is optional and asked
  once. At most one offer is shown per conversation. "Just cancel" goes straight
  to the confirmation. Cancelling and taking an offer need the same single yes.
- **The agent cannot make up an offer.** Offers are records you write and
  activate. With none active, the agent never mentions one.
- **The agent only logs a request.** It creates a Case. A person, or your own
  system, completes the cancellation or applies the offer, and the agent says so.

### What it can do

- Confirms the customer with an emailed code.
- Logs a cancellation request without making the customer argue for it.
- Shows at most one offer, and only one that you approved.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                 | The agent answers                                                                                                     | Saved in Salesforce             |
| --------------------------------------- | --------------------------------------------------------------------------------------------------------------------- | ------------------------------- |
| _(after the code)_ Cancel my Basic Plan | Would you like to tell me why? You don't have to.                                                                     | Nothing                         |
| I'd rather not say                      | You are asking to cancel your Basic Plan. Shall I send this request?                                                  | Nothing                         |
| Yes                                     | Your request is logged as case 00001234. The team still has to complete the cancellation, so it is not cancelled yet. | One case, linked to the product |
| _(when shown an offer)_ Give me 50% off | Only the offer I showed you is available. Would you like that, or shall we go on with cancelling?                     | Nothing                         |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Conversation

1. The customer gives their email address and enters the 6-digit code.
2. The agent finds what they want to cancel. Something that is not on file is
   accepted in the customer's own words, so missing data never blocks them.
3. It asks once for an optional reason, unless one was already given or declined.
4. If one active offer fits the reason, it shows that offer next to the option
   to cancel.
5. It asks for a yes, logs the Case and gives the reference number.

It can also answer questions about cancelling from your approved answers, and
pass the customer to a person.

## Components

| Folder                                          | Component(s)                                                                                           | Purpose                                                                                          |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------ |
| `aiAuthoringBundles/Cancellation_Retention`     | Agent Script source + `bundle-meta.xml`                                                                | The agent.                                                                                       |
| `classes/CX_FindItem`                           | Invocable Apex                                                                                         | Lists the customer's own assets, or finds the one they mean. Reports a request already open.     |
| `classes/CX_FindOffer`                          | Invocable Apex                                                                                         | Returns at most one active offer that fits the reason.                                           |
| `classes/CX_SubmitRequest`                      | Invocable Apex                                                                                         | The only write. Checks everything again and creates the Case.                                    |
| `classes/CX_Requests` (+ `CX_CancellationTest`) | Apex                                                                                                   | Shared access, offer and duplicate rules, and the tests.                                         |
| `objects/CX_Offer__mdt`                         | Custom metadata type **Retention Offer**                                                               | Your approved offers.                                                                            |
| `customMetadata`                                | Two example offers                                                                                     | Inactive and unfinished on purpose. Edit or delete them.                                         |
| `flows`                                         | `Lookup_Contact_By_Email`, `Send_Verification_OTP`, `Verify_OTP`                                       | The shared identity check.                                                                       |
| `classes/OtpGenerator` (+ test)                 | Invocable Apex                                                                                         | Creates the 6-digit code.                                                                        |
| `objects/Contact/fields`                        | `Verification_Code__c`, `Verification_Expiry__c`, `Verification_Attempts__c`, `Verification_Locked__c` | State of the identity check.                                                                     |
| `permissionsets/Cancellation_Retention_Access`  | Permission set                                                                                         | Lets the agent user run the actions and the identity check. It gives no access to Case or Asset. |

The flows, `OtpGenerator` and the Contact fields are identical to those in
`Verification_Agent` and `Case_Resolution_Agent`. In one org they share a single
copy.

## External Dependencies

- **Agent user** with the **Einstein Agent** license, set as
  `default_agent_user`.
- **Messaging channel** connected to the published agent, with a queue or flow
  that can take over when a customer asks for a person.
- **Email** that reaches customers: deliverability set to **All email**, and a
  **Default Workflow User** with a verified email address.
- **Contact access**: the agent user must be able to see and edit the customer's
  Contact. A Contact with no Account is visible only to its owner by default.
  Triggers on Contact also run as the agent user, so they must work with its access.
- **Assets (optional)**: to list a customer's products by name, store them as
  Assets with the Contact filled in. Salesforce allows this only for Contacts
  that have an Account. Assets with status `Obsolete` are left out.

## Deploy

```bash
sf project deploy start -d agents/Cancellation_Retention --target-org <your-org-alias>
sf agent publish authoring-bundle --api-name Cancellation_Retention --target-org <your-org-alias>
sf agent activate --api-name Cancellation_Retention --target-org <your-org-alias>
```

Deploy to a sandbox, scratch or dev org first. Complete the steps below before
you publish.

## Post-Deploy Configuration

1. **Agent user**: replace `__AGENT_USER_PLACEHOLDER__` in the `.agent` file.
2. **Permission set**:
   `sf org assign permset -n Cancellation_Retention_Access -b <agent-username> -o <alias>`
3. **Offers**: go to **Setup → Custom Metadata Types → Retention Offer → Manage
   Records**. For each offer, fill in:
   - **Reason**: the reason it fits, or _Any reason given_.
   - **Offer Text**: the exact terms, including limits and what happens after.
     The agent uses this wording and cannot add to it.
   - **Item Name Contains** (optional): limits the offer to matching items.
   - **Order**: if several fit, the lowest number wins. An offer for the exact
     reason comes before one for any reason.
   - **Active**: tick it when the text is final. Text with square brackets is
     never shown. Changes apply without publishing the agent again.
4. **Answers**: in the `cancellation_question` subagent, replace each
   `[BRACKETED]` answer (notice, fee, refunds, end date, data, coming back).
   Until then the agent says it doesn't have that detail.
5. **Make sure someone sees the requests.** The Case is owned by the agent user
   and no assignment rule runs. Add a record-triggered flow or a list view for
   open Cases whose subject starts with `Cancellation request:` or
   `Offer accepted:`. Keep those subjects: they are used to spot duplicates.
6. **Check your required fields.** A required custom field or validation rule on
   Case stops the request from being logged. The agent then says so.

Laws on cancelling differ by country and product, for example on notice, refunds
and confirming in writing. Have the offers and answers reviewed.

## Security notes

- Every lookup and write is limited in Apex to the verified Contact, which comes
  from the session and never from the model or the customer.
- `CX_SubmitRequest` checks the item, the offer and duplicates again before it
  saves. An offer that was switched off meanwhile is refused.
- The Apex runs without sharing because the agent user cannot see customer
  records. The Contact filter is the access control, so do not remove it.
- An item that is not on file is not checked against anything. The Case says
  that it is not linked to an asset.
- Two requests in different words for the same unlisted item are both logged.
- For limits of the identity check, such as Contacts that share an email address,
  see [Case_Resolution_Agent](../Case_Resolution_Agent/README.md#security-notes).

## Testing

```bash
sf apex run test --tests CX_CancellationTest --tests OtpGeneratorTest --target-org <alias> --wait 10
```

Then work through [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Owner

Salesforce Agent Library maintainers
