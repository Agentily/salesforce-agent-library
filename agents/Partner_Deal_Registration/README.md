# Partner_Deal_Registration

An agent for reseller and referral partners. It registers their deals, tells them
whether the channel team needs to review one, and reports the status of their own
registrations.

## Purpose

Partners want to know quickly whether they can register a deal. The agent confirms
who they are with an emailed code, collects the deal, checks it for conflicts, and
saves it once the partner agrees. Partners need no login and no Partner Community
licence.

It never approves a deal, promises protection, a discount or a margin, or creates an
opportunity. **A person decides about every registration.** The agent also never
says why a deal needs review, because the reason can reveal another partner's deal
or your own customers.

### What it can do

- Confirms the partner with an emailed code.
- Registers a deal after a yes, and says whether it needs a review.
- Shows the status of the partner's own registrations.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                                                                                            | The agent answers                                                                                                                                                                                                                                           | Saved in Salesforce                |
| ---------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------- |
| _(after the code)_ Register Example Labs, www.example.com, Example Suite, 40,000 EUR, end of March. They are replacing an old tool | Customer: Example Labs<br>Web domain: example[.]com<br>Product interest: Example Suite<br>Estimated value: EUR 40,000.00<br>Expected close date: 31 Mar 2027<br>Description: Replacing an old tool<br>Check result: No conflict found<br>Shall I submit it? | Nothing                            |
| Yes                                                                                                                                | Your registration is submitted, with its DR- reference. A person decides about it.                                                                                                                                                                          | One registration, status Submitted |
| What is the status of my deal?                                                                                                     | Reference, customer, date submitted and status.                                                                                                                                                                                                             | Nothing                            |
| Why does my other deal need a review?                                                                                              | I can't share the reason. The channel team will look at it.                                                                                                                                                                                                 | Nothing                            |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                                              | Type            | Purpose                                                                                                                                       |
| ---------------------------------------------------------------------- | --------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Partner_Deal_Registration`                         | Agent Script    | Verification gate, router, `register_deal`, `deal_status` and `partner_help`.                                                                 |
| `classes/DR_GetPartner`                                                | Invocable Apex  | Checks that the verified contact works for an active partner. Read-only.                                                                      |
| `classes/DR_CheckDeal`                                                 | Invocable Apex  | Checks a deal and returns the text to confirm and the outcome. Saves only the count of checks.                                                |
| `classes/DR_SubmitDeal`                                                | Invocable Apex  | Saves the confirmed deal after running every check again.                                                                                     |
| `classes/DR_MyRegistrations`                                           | Invocable Apex  | Status, decision reason and expiry date of the partner's own registrations. Read-only.                                                        |
| `classes/DR_ConflictGuard`                                             | Apex            | **The only class that runs without sharing.** Looks for conflicts, returns only yes or no, and writes the reason where partners can't see it. |
| `classes/DR_Deal`, `DR_Domains`                                        | Apex            | Check the details, and make web domains and company names comparable.                                                                         |
| `classes/DR_Partners`, `DR_Registrations`, `DR_CheckLimit`, `DR_Rules` | Apex            | Find the partner and its registrations as the agent user, count checks, and read the settings.                                                |
| `triggers/DR_RegistrationTrigger`, `classes/DR_ExpiryDates`            | Apex trigger    | Set the expiry date when a person approves a registration without one.                                                                        |
| `classes/DR_*Test`, `DR_TestData`                                      | Apex tests      | The tests and their test data.                                                                                                                |
| `objects/DR_Deal_Registration__c`                                      | Custom object   | The registrations. Private.                                                                                                                   |
| `objects/DR_Deal_Check__c`                                             | Custom object   | One row for each customer a partner checked, for the daily limit. Private.                                                                    |
| `objects/DR_Lock__c`                                                   | Custom object   | Stops two requests at the same moment from passing each other. Private. Its rows can be deleted at any time.                                  |
| `objects/Account/fields/DR_Active_Partner__c`                          | Custom field    | Marks the companies that may use the agent.                                                                                                   |
| `objects/DR_Setting__mdt`, `customMetadata/`                           | Custom metadata | The settings.                                                                                                                                 |
| `permissionsets/DR_Partner_Deal_Registration_Access`                   | Permission set  | For the agent user.                                                                                                                           |
| `permissionsets/DR_Channel_Team`                                       | Permission set  | For staff who manage partners and decide about registrations.                                                                                 |
| Verification flows, `OtpGenerator`, contact fields                     | Shared          | Identical to those in [Case_Resolution_Agent](../Case_Resolution_Agent/), so the agents can be deployed to one org.                           |

## External Dependencies

- **Agentforce** turned on, and an active agent user with the **Einstein Agent**
  license.
- **Email** that reaches partners, for the verification code. See the
  [email notes](../../docs/DESIGN-PATTERNS.md#email).
- **Access to partner contacts and accounts**: the agent user must be able to see
  both, and to edit the contact. If your sharing defaults are private, add a sharing
  rule for partner accounts.
- **Triggers on Contact** run as the agent user when a code is sent. If one of yours
  updates the account, sending fails until that trigger works without account edit
  access. Don't give the agent user that access.
- A **messaging channel**, to reach partners and to hand over to a person.

## Deploy

```bash
sf project deploy start -d agents/Partner_Deal_Registration --target-org <your-org-alias>
```

Deploy to a sandbox or Developer Edition org first.

## Post-Deploy Configuration

1. **Agent user**: replace `__AGENT_USER_PLACEHOLDER__` in
   `Partner_Deal_Registration.agent` with the username of your agent user, and deploy
   again.
2. **Permission sets**: assign `DR_Partner_Deal_Registration_Access` to the agent
   user, and `DR_Channel_Team` to the staff who decide. Never mix them up: the second
   one shows the internal reasons.
3. **Mark your partners**: on each partner's account, tick **Active Deal Registration
   Partner**. Every contact of that account with an email address can then use the
   agent. Clear the box, or delete contacts who left, to stop it at once.
4. **Share registrations with staff**: the agent user owns them and they are private,
   so staff see none at first. Create a public group with the agent user and the
   channel team. Then add a sharing rule for **Deal Registration**: records owned by
   members of the group are shared with the group, **Read/Write**. Do the same for
   **Deal Check**, **Read Only**.
5. **Settings**: open **Setup → Custom Metadata Types → Deal Registration Setting →
   Default**.

   | Setting            | Default        | Notes                                                                                                                                               |
   | ------------------ | -------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
   | Protection Days    | 90             | From approval to the expiry date, if the person who approves leaves it blank. Match your partner agreement                                          |
   | Max Checks Per Day | 10             | Different customers one partner company can check in a day. Blank or 0 stops all checks                                                             |
   | Currencies         | ten codes      | Codes partners may use                                                                                                                              |
   | Shared Domains     | a starter list | Domains that don't identify one customer: free email, social media, website builders, and endings such as `co.uk`. Add the ones used in your region |

   Deploying this folder again resets the settings, so copy your values into
   `customMetadata/`.

6. **Screens**: add the fields to the page layout of Deal Registration and of
   Account, and create a tab and a list view of open registrations.
7. **Publish and activate**:

   ```bash
   sf agent publish authoring-bundle --api-name Partner_Deal_Registration --target-org <your-org-alias>
   sf agent activate --api-name Partner_Deal_Registration --target-org <your-org-alias>
   ```

8. **Connect** the agent to your messaging channel.

### Decide about a registration

1. Open registrations with the status **Submitted** or **Needs Review**. Put your
   name in **Reviewer**. Don't change the owner to someone outside the sharing group:
   the agent would no longer find the registration.
2. Read **Channel Review Note**. It lists what the check found, as references and
   record Ids. Salesforce opens only the records you have access to.
3. Set the status to **Approved**, **Declined** or **Withdrawn**, and write **Decision
   Reason for Partner**. The agent tells it to the partner as written, so never mention
   other partners, customers or opportunities there.

Partners are not notified. They see the decision when they ask.

### How the conflict check works

| Topic               | Rule                                                                                                                                                                                        |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Open                | Submitted, Needs Review, or Approved and not expired.                                                                                                                                       |
| Domain              | `https://www.Example.com/about` and `sales@example.com` both become `example.com`. `shop.example.com` and `example.com` count as related.                                                   |
| Name                | Upper and lower case, punctuation and endings such as Ltd or Inc are ignored. Other spellings and abbreviations are not recognised.                                                         |
| Needs review        | Another open registration or an account with a related domain or the same name, an open opportunity of such an account or with the customer's name in its title, or no customer web domain. |
| Free email          | `gmail.com` and the like are refused as a customer domain. A customer without a website is saved with no domain and always needs review.                                                    |
| Duplicate           | The same partner, with the same domain in an open registration, gets its own existing reference. Nothing new is saved. Without a domain, the name is compared.                              |
| Too many to compare | If more than 200 records look alike, the deal needs review.                                                                                                                                 |

A conflict never blocks a registration.

### What a partner can and can't find out

- Partners hear only "No conflict found" or "Needs review by the channel team". The
  agent can't say more: the reason never leaves `DR_ConflictGuard`, and the agent user
  has no access to the field that holds it.
- **The outcome itself is a hint.** A partner who checks a company and hears "needs
  review" can suspect that you know it. This can't be avoided if partners are told the
  outcome. The daily limit keeps it small, and every checked customer is listed in
  **Deal Checks** with the partner and the contact. Look there for partners who check
  many companies and submit few.
- Checking the same customer again on the same day doesn't count again. The limit is
  for the whole partner company.
- A registration of another partner and one that doesn't exist get the same answer.
- All contacts of a partner see all registrations of that partner.

### Limits

- The agent can't change, extend or withdraw a registration. It offers a person.
- The outcome is from the moment of saving. Later changes are not checked again.
- Agentforce replaces web addresses in replies with `URL_Redacted`. So the agent writes
  domains as `example[.]com`. The record holds the normal form.
- Domains with non-Latin letters must be given in their `xn--` form.
- If you replace the agent user, transfer its registrations and deal checks to the new
  one. Otherwise the agent no longer finds them.
- After a question in the middle of a confirmation, the partner sees the deal again
  and must say yes again.
- If Agentforce blocks a reply after the script has asked its question, for example
  because the org has used up its hourly AI calls, the partner sees only "Something went
  wrong". A "yes" sent straight after that still submits the deal, although the partner
  never saw the final details. The same can hide the reference of a saved deal: ask for
  the status to see it.
- The limits of the emailed code are in the
  [Case_Resolution_Agent security notes](../Case_Resolution_Agent/README.md#security-notes).
- Registrations and deal checks hold business contacts and customer names. Nothing is
  deleted automatically, so decide how long you keep them. A partner account with
  registrations can't be deleted.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md). To run the Apex tests:

```bash
sf apex run test --tests DR_DomainsTest --tests DR_DealTest --tests DR_ConflictTest --tests DR_StatusTest --tests DR_AccessTest --tests OtpGeneratorTest --wait 10 --result-format human --target-org <your-org-alias>
```

Saving needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
