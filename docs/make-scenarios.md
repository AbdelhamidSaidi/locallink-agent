# Make.com scenarios

Two Make.com scenarios connect Salesforce and the Telegram bot. Salesforce never talks to Telegram directly.

## 1. Integration Salesforce, Telegram Bot (Salesforce → Telegram)

Sends approved outreach to suppliers.

- **Trigger:** every 15 minutes, watch Salesforce Tasks for new approved drafts. The agent creates such a Task when the buyer approves ("j'approuve", "envoie-le").
- **Action:** send the message to the supplier on Telegram ("vous avez une commande de…").
- In a live demo, use **Run once** instead of waiting for the schedule.

## 2. Integration Telegram Bot, Salesforce (Telegram → Salesforce)

Runs instantly on every message the bot receives.

1. **Log the message.** Every incoming message is saved in Salesforce as a Task with the subject `LocalLink - message client (Telegram)`. The Apex trigger `LocalLinkSupplierReply` turns an `OUI` or `NON` into a `supplier confirmed` or `supplier declined` Task for the buyer, which the agent reads.
2. **Route the message** with a router:

| Route | Condition | Steps |
| --- | --- | --- |
| Start registration | text is `/inscription` | Reset the registration record in the Make data store `LocalLink inscriptions` (key = Telegram chat ID, every field set to `-`), ask question 1 |
| Registration step | a registration record exists | A second router finds the first field still `-`, saves the answer, asks the next question (name → city → type → category → capacity → inclusion remark → consent) |
| Create account | all fields filled and reply contains `OUI` | Create the supplier Account in Salesforce (inclusion remark in the Description as "Additional remarks (a plus)", chat ID in Account Number), confirm on Telegram, delete the registration record |
| Help | text contains `help` | Send the command list |
| Profile commands | text matches `profil`, `modifier` or `supprimer` | Find the Account whose Account Number is the chat ID (SOQL), then a third router: `/profil` sends the details, `/modifier` appends the text to the Description, `/supprimer` deletes the Account; each confirms on Telegram |

Deleting the registration record after the account is created matters: otherwise a later `OUI` sent to a buyer would match the "create account" route again and try to create a duplicate Account.
