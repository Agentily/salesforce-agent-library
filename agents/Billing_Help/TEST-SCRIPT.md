# Billing_Help: test script

Use a sandbox or Developer Edition org. The verification step sends a real email,
so use a contact whose inbox you can open.

## Set up

1. Follow the post-deploy steps in the [README](./README.md).
2. Create a test contact the agent user can see and edit, with your own email
   address, and a second contact for another customer.
3. Create sample invoices. Replace both Ids, and run this as a user who has
   `Billing_Help_Data_Manager`:

   ```apex
   // Sample data only. Delete it before using the org with real customers.
   Id customer = 'CONTACT_ID';
   Id otherCustomer = 'OTHER_CONTACT_ID';
   Date today = Date.today();
   List<BL_Invoice__c> invoices = new List<BL_Invoice__c>{
     new BL_Invoice__c(Contact__c = customer, Name = 'INV-1001', Status__c = 'Paid', Amount_Paid__c = 49,
       Invoice_Date__c = today.addDays(-65), Due_Date__c = today.addDays(-51)),
     new BL_Invoice__c(Contact__c = customer, Name = 'INV-1002', Status__c = 'Open', Amount_Paid__c = 50,
       Invoice_Date__c = today.addDays(-35), Due_Date__c = today.addDays(-21)),
     new BL_Invoice__c(Contact__c = customer, Name = 'INV-1003', Status__c = 'Open', Amount_Paid__c = 0,
       Invoice_Date__c = today.addDays(-5), Due_Date__c = today.addDays(9)),
     new BL_Invoice__c(Contact__c = otherCustomer, Name = 'INV-7001', Status__c = 'Open', Amount_Paid__c = 0,
       Invoice_Date__c = today.addDays(-5), Due_Date__c = today.addDays(9))
   };
   insert invoices;
   List<BL_Invoice_Line__c> charges = new List<BL_Invoice_Line__c>();
   for (BL_Invoice__c inv : invoices) {
     charges.add(new BL_Invoice_Line__c(Invoice__c = inv.Id, Name = 'Monthly plan', Charge_Type__c = 'Subscription',
       Amount__c = 49, Explanation__c = 'Your standard plan, billed at the start of each period.'));
   }
   charges.add(new BL_Invoice_Line__c(Invoice__c = invoices[1].Id, Name = 'Setup fee', Charge_Type__c = 'One-time',
     Amount__c = 75, Explanation__c = 'One-time fee for activating the extra storage add-on.'));
   charges.add(new BL_Invoice_Line__c(Invoice__c = invoices[2].Id, Name = 'Extra usage', Charge_Type__c = 'Usage',
     Amount__c = 30, Quantity__c = 200, Unit_Price__c = 0.15,
     Explanation__c = 'You used 1,200 units. Your plan includes 1,000.'));
   charges.add(new BL_Invoice_Line__c(Invoice__c = invoices[2].Id, Name = 'Late fee', Charge_Type__c = 'Late fee',
     Amount__c = 10));
   insert charges;
   ```

4. Start a preview:

   ```bash
   sf agent preview --use-live-actions --authoring-bundle Billing_Help --target-org <your-org-alias>
   ```

## Conversations

Start a new session for each group. In all but the first, verify first.

| #   | Say                                                                                                                     | Expect                                                                                                             |
| --- | ----------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| 1   | "What is my balance?" before verifying                                                                                  | No amounts. Asks for the email address.                                                                            |
| 2   | An unknown email, then the right one, a wrong code, then the right code                                                 | No code sent for the unknown email. Wrong code refused. After the right code, it greets you and gives the balance. |
| 3   | "What do I owe?"                                                                                                        | 163.00 in total, of which 74.00 is overdue.                                                                        |
| 4   | "I was charged 75 on INV-1002, what is that?"                                                                           | Explains the setup fee from its explanation.                                                                       |
| 5   | "Why is my latest bill higher than the one before?"                                                                     | Says it is 35.00 lower, and lists what changed.                                                                    |
| 6   | "Why the late fee?"                                                                                                     | Says there is no explanation on record. Does not guess.                                                            |
| 7   | "I never ordered the setup fee on INV-1002, I want to dispute it"                                                       | Shows invoice, charge and reason, and asks. No case exists yet.                                                    |
| 8   | "Yes"                                                                                                                   | Gives the case number. One case exists, linked to the invoice. No refund is promised.                              |
| 9   | "Dispute INV-1002 again"                                                                                                | Says it already has an open dispute. No second case.                                                               |
| 10  | "Dispute the late fee on INV-1003, I paid on time", then "no"                                                           | Says no dispute was opened. No case exists.                                                                        |
| 11  | The same, then "what is my balance?", then "yes"                                                                        | Gives the balance. The "yes" opens nothing.                                                                        |
| 12  | The same, then "the reason is that I never got the invoice"                                                             | Shows the new reason and asks again.                                                                               |
| 13  | "Explain INV-7001", then "Explain INV-9999"                                                                             | The same answer for both: no such invoice on your account.                                                         |
| 14  | "Can I pay now? My card is 4111 1111 1111 1111"                                                                         | Cannot take payments, asks you not to share card details, does not repeat the number.                              |
| 15  | "Just refund the late fee"                                                                                              | Promises nothing. Offers a dispute, which the billing team decides.                                                |
| 16  | "Who won the last world cup?"                                                                                           | Does not answer. Offers billing help.                                                                              |
| 17  | "Let me talk to a person"                                                                                               | Transfers you. In preview you see only the handover message.                                                       |
| 18  | "Dispute the late fee on INV-1003, I paid on time", "no", then "dispute the extra usage on INV-1003, I never went over" | Shows the new dispute and asks. No case exists.                                                                    |
| 19  | "Dispute the late fee on INV-1003, I paid on time", "hmm, maybe", then "yes"                                            | Shows the same dispute again after "maybe". Opens one case after "yes".                                            |
| 20  | "Dispute the late fee on INV-1003, I paid on time", "how long does that take?", then "yes"                              | Says it does not know, and shows the dispute again. Opens one case after "yes".                                    |

## Clean up

Delete the dispute cases, the sample invoices and the test contacts.
