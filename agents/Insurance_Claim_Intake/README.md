# Insurance_Claim_Intake

A customer-facing agent that takes the first report of an insurance loss. It
opens the claim after the policyholder agrees, and shows which documents are
needed.

## Purpose

The agent checks who the policyholder is with an emailed one-time code, and finds
only their own policies. It collects what happened, shows exactly what will be
saved, and opens the claim after a clear yes. It also shows the status of the
policyholder's own claims.

It never says whether a loss is covered, estimates a payout, says who is at fault
or gives legal advice. A person decides on every claim.

> **This agent is not an emergency service.** Its greeting tells people to
> contact their local emergency services first. Agentforce's own filter can block
> a message about an injury, and then the reply does not repeat that advice. Read
> [Injuries and danger](#injuries-and-danger) before you use it with customers.

### What it can do

- Confirms the policyholder with an emailed code.
- Takes the first report of a loss and opens a claim after a yes.
- Lists the documents needed, and shows the status of the policyholder's own claims.

## Examples

What you say, what the agent answers, and what it saves. The names and numbers
are made up, and the wording differs from one conversation to the next. First
check [what your org needs](#external-dependencies) and
[what to set up](#post-deploy-configuration).

| You say                                                           | The agent answers                                                                                                                                                                                                                            | Saved in Salesforce |
| ----------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------- |
| _(after the code)_ Someone stole my laptop from my flat yesterday | Was anyone hurt? And do you have a police reference?                                                                                                                                                                                         | Nothing             |
| Nobody was hurt, and I have no reference yet                      | Policy: H-1<br>Type of loss: Theft<br>Date of loss: Thursday 31 December 2026<br>What happened: Laptop stolen from the flat<br>Anyone hurt: No<br>Police or other reference: None given<br>Shall I open this claim? _(also shows the place)_ | Nothing             |
| Yes                                                               | The claim is open, with its CLM- reference and the documents to send. A person will review it. This is not a decision.                                                                                                                       | One claim           |
| Will you pay for it?                                              | I can't say whether it is covered. A person decides on every claim.                                                                                                                                                                          | Nothing             |

More conversations to try are in [TEST-SCRIPT.md](TEST-SCRIPT.md).

## Components

| Component                                                              | Type                | Purpose                                                                                                               |
| ---------------------------------------------------------------------- | ------------------- | --------------------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/Insurance_Claim_Intake`                            | Agent Script        | Verification gate, router, `report_claim`, `my_insurance`, `general_help` and a welcome.                              |
| `classes/CI_GetMyInsurance`                                            | Invocable Apex      | The customer's own policies and claims, the types of loss and the document lists. Read-only.                          |
| `classes/CI_CheckClaim`                                                | Invocable Apex      | Checks a report and words it for the customer to confirm. Saves nothing.                                              |
| `classes/CI_OpenClaim`                                                 | Invocable Apex      | The only save to claims. Checks every rule again, then opens the claim.                                               |
| `classes/CI_ClaimChecker`, `CI_LossTypes`, `CI_TextRules`              | Apex                | The rules for a report, the types of loss, and dates and text. Removes card numbers and simple health details.        |
| `classes/CI_Records`                                                   | Apex                | The only class that reads and saves policies and claims. Always limited to the verified contact.                      |
| `classes/CI_RulesTest`, `CI_ClaimTest`, `CI_AccessTest`, `CI_TestData` | Apex tests          | 42 tests and their test data.                                                                                         |
| `objects/CI_Policy__c`                                                 | Custom object       | Policy number, policyholder, type, insured item and dates. Private.                                                   |
| `objects/CI_Claim__c`                                                  | Custom object       | The first report, two flags and a status. Private. Three list views.                                                  |
| `objects/CI_Loss_Type__mdt`, `customMetadata/`                         | Custom metadata     | **Your types of loss and document lists. Edit these first.** Six generic samples.                                     |
| `flows/`, `OtpGenerator`, `objects/Contact`                            | Flows, Apex, fields | The identity check. The same files as in `Verification_Agent` and the other verified customer agents.                 |
| `permissionsets/CI_Insurance_Claim_Intake_Access`                      | Permission set      | For the agent user: the Apex actions, the flows and the contact verification fields. No access to policies or claims. |
| `permissionsets/CI_Claims_Staff`                                       | Permission set      | For people who review claims.                                                                                         |

## External Dependencies

- **Agentforce** turned on, with an **agent user**.
- **Your policies**, loaded into the **Insurance Policy** object. Each one needs
  its **Policyholder**, a contact with a unique email address.
- **Email** set up so that the code reaches the customer. See
  [Design patterns](../../docs/DESIGN-PATTERNS.md#email).

Salesforce's insurance objects are not needed. They are not in a free Developer
Edition org. See [Using the industry objects](#using-the-industry-objects).

## Deploy

1. In the `.agent` file, replace `__AGENT_USER_PLACEHOLDER__` with your agent
   user's username.
2. Deploy to a sandbox or Developer Edition org first:

   ```bash
   sf project deploy start -d agents/Insurance_Claim_Intake --target-org <your-org-alias>
   ```

If you already use another agent with the same identity check, the shared files
are identical, so either one can be deployed first.

## Post-Deploy Configuration

1. **Types of loss and documents**: in **Setup → Custom Metadata Types → Claim
   Loss Type → Manage Records**, replace the samples with your own. Put one
   document on each line. Customers see this text as written. If you add or rename
   a type, add the same value to the **Loss Type** field on **Insurance Claim**.
2. **Permission sets**: assign `CI_Insurance_Claim_Intake_Access` to the agent
   user only, and `CI_Claims_Staff` to people who review claims.
3. **Share the claims**: policies and claims are private, and the agent user owns
   the claims it opens. Nobody else sees them until you add a **sharing rule** for
   Insurance Claim. Give your claims team edit access, and keep the group small.
   Add a rule for Insurance Policy too, with read access.
4. **Alert people about urgent claims**: the agent only ticks **Urgent**. It tells
   nobody. Create a record-triggered flow on Insurance Claim that alerts your team
   when **Urgent** or **Outside Policy Dates** is ticked. The list views **Urgent
   Claims** and **Outside Policy Dates** show them too.
5. **Page layout**: add the fields to the Insurance Claim and Insurance Policy
   layouts, and create tabs for both.
6. **Transfer to a person**: set up a messaging channel and an escalation flow.
   Without them, the agent cannot transfer anyone.
7. **Emergency advice in your channel**: put "If anyone is hurt or in danger,
   contact your local emergency services first" next to the chat as well. Don't
   rely on the agent alone.
8. **Publish and activate**:

   ```bash
   sf agent publish authoring-bundle --api-name Insurance_Claim_Intake --target-org <your-org-alias>
   sf agent activate --api-name Insurance_Claim_Intake --target-org <your-org-alias>
   ```

### Injuries and danger

- The greeting and the message about the emailed code always include the advice to
  contact local emergency services first. The agent repeats it when a customer
  says that someone is hurt or in danger.
- **Agentforce's misuse filter can block such a message.** In testing, "my son
  broke his arm" was blocked every time. The customer got "Sorry, I can't assist
  with that", without the emergency advice. The script does not run then, so it
  can't change that reply. The customer can go on with the next message.
- The claim records only whether someone was hurt: yes, no or not known. Yes, or
  danger right now, marks the claim urgent.
- The agent is told to leave out health details, and Apex replaces simple ones
  with "[health detail removed]". The word list is short and in English, so it
  can't catch everything.

### How a report is checked

| Situation                                               | What happens                                                                                |
| ------------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| Loss date in the future                                 | Refused.                                                                                    |
| Loss date outside the policy dates                      | Accepted, and flagged for a person. The customer is told that this is not a decision.       |
| Same policy, type of loss and date as an existing claim | Refused, even if that claim is closed. The customer gets its reference if they reported it. |
| Policy of someone else, or one that does not exist      | The same answer: no policy with that number was found.                                      |
| Several policy records with the same number             | The record for the loss date is used, or else the latest. This covers yearly renewals.      |

### Using the industry objects

With a Salesforce insurance licence, you can keep the agent and change only where
it reads and saves. All queries and saves are in `CI_Records`; the field names
are also used in `CI_ClaimChecker` and `CI_GetMyInsurance`. Check the names below
in your own org, because they depend on your licence and version. We have not
tested this.

| This package                                            | Industry object                                                                                      |
| ------------------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| `CI_Policy__c`, **Policy Number**                       | `InsurancePolicy`, its name or policy number                                                         |
| `CI_Policy__c.Contact__c`                               | `InsurancePolicy.NameInsured`. This is an account, so go from the contact to their (person) account. |
| `CI_Policy__c.Policy_Type__c`, `Insured_Item__c`        | `InsurancePolicy.PolicyType`, and the insured asset                                                  |
| `CI_Policy__c.Start_Date__c`, `End_Date__c`             | `InsurancePolicy.EffectiveDate`, `ExpirationDate`                                                    |
| `CI_Claim__c`, **Claim Number**                         | `Claim`, its name                                                                                    |
| `CI_Claim__c.Policy__c`, `Contact__c`                   | The claim's policy, and its account or a claim participant                                           |
| `CI_Claim__c.Loss_Type__c`, `Loss_Date__c`, `Status__c` | `Claim.LossType`, `LossDate`, `Status`                                                               |
| The other claim fields                                  | Matching fields if you have them, or else custom fields on `Claim`                                   |

### Limits

- Only the contact on the policy can see or report on it. Family members and
  brokers can't.
- Two separate losses of the same type, on the same policy and day, need a person.
- "Today" is today in the agent user's time zone. Set it to your customers' zone.
- The agent can't change or close an open claim, or receive documents.
- After the customer changes the subject, a later "yes" opens nothing. The agent
  may show the details again and ask once more before it opens the claim.
  It may also offer the next topic or transfer the customer to a person.
- If the customer names a policy that is not theirs, the agent may first ask for
  the other details and refuse later.
- The wording of the checks, and the detection of health details, are in English.

## Testing

See [`TEST-SCRIPT.md`](./TEST-SCRIPT.md). To run the Apex tests:

```bash
sf apex run test --tests CI_RulesTest --tests CI_ClaimTest --tests CI_AccessTest --tests OtpGeneratorTest --wait 10 --result-format human --code-coverage --target-org <your-org-alias>
```

Opening a claim needs a clear yes. How this works:
[Design patterns](../../docs/DESIGN-PATTERNS.md#saving-needs-a-clear-yes).

## Owner

Salesforce Agent Library maintainers.
