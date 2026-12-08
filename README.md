# LocalLink Agent 🏆

![Deloitte Hackathon Stagiaires FY27 – Winner](https://img.shields.io/badge/Deloitte%20Hackathon%20Stagiaires%20FY27-Winner-86BC25?style=for-the-badge)

> **🏆 Winning project of the Deloitte Hackathon Stagiaires FY27**, Casablanca, 4 December 2026.
> Built solo by Abdelhamid Saidi. The win came with a selection for an internship in Deloitte's Customer team.

LocalLink Agent turns one sentence from a buyer into a ranked, explained list of local suppliers in Morocco (cooperatives, small and medium businesses), and sends nothing without the buyer's approval. Suppliers take part from a Telegram bot, so they never need Salesforce.

> The model understands, the rules decide, the human validates.

All data in this project is fictional demo data.

## How it works

1. **Request.** The buyer types a need in plain words in Salesforce, for example "1000 gilets de sécurité imprimés, Casablanca, 3 semaines".
2. **Understanding.** An AI model extracts the product, quantity, city and deadline.
3. **Search.** Only suppliers who registered and gave consent are searched.
4. **Score.** Fixed rules rate each supplier out of 100. Paying never changes a score.
5. **Approval.** The buyer approves the draft. Only then is the message sent to the supplier on Telegram.
6. **Reply.** The supplier answers `OUI` or `NON` on Telegram. The agent tells the buyer, and offers to contact the next supplier after a `NON`.

### Scoring

| Criterion | Weight |
| --- | --- |
| Capacity to deliver on time | 35% |
| Category fit | 30% |
| Verification level | 20% |
| Distance | 15% |

Buyers can change the weights with the `/poids` command (Dickson 1966 weights, equal weights, or their own percentages).

### Urgency mode

For orders due within 48 hours, the agent splits the quantity across nearby small suppliers by capacity:

- capacity over 48 h = monthly capacity × 2 / 30, rounded down;
- up to 135 km: same-day delivery;
- 135 to 270 km: next-day delivery, so one production day less;
- over 270 km: not contacted.

The 135 km and 270 km limits come from Moroccan driving-time rules (4 h 30 of continuous driving, 9 h per day, at a 60 km/h average), halved as a safety margin.

## Components

| Part | Technology | What it does |
| --- | --- | --- |
| LocalLink Agent | Salesforce Agentforce (Employee Agent) | Understands the buyer's request, calls the ranking actions, drafts and logs the outreach |
| Ranking and scoring | Apex (`salesforce/classes`) | Fixed-rule score out of 100, consent filter, urgency split |
| Supplier replies | Apex trigger `LocalLinkSupplierReply` + class `LocalLinkSupplierReplies` | Turns a Telegram `OUI` / `NON` into a follow-up task for the buyer, read by the agent |
| Supplier channel | Telegram bot + Make.com | Registration, replies and profile commands (see [docs/make-scenarios.md](docs/make-scenarios.md)) |

### Telegram commands for suppliers

| Command | Effect |
| --- | --- |
| `/inscription` | Register in 7 questions: name, city, type, category, monthly capacity, inclusion remark (or `-`), consent |
| `OUI` / `NON` | Accept or decline a buyer's request |
| `/profil` | Show your profile as stored in Salesforce |
| `/modifier <texte>` | Add an update to your profile details |
| `/supprimer` | Delete your profile |
| `/help` | List the commands |

The inclusion remark (for example women-led, or employing people with disabilities) is shown in the supplier's account details as a plus.

## Repository layout

```
salesforce/
  classes/     Apex classes and their tests (ranking, scoring, outreach, KPIs, supplier replies)
  triggers/    LocalLinkSupplierReply (Task, after insert)
docs/
  make-scenarios.md            The two Make.com scenarios linking Telegram and Salesforce
  architecture-v6-nov-2026.md  Earlier architecture write-up (agent version 6, before the Telegram channel)
deck/
  LocalLink_Agent_pitch_FR.pptx  Final pitch deck (French)
  build_deck.js                  pptxgenjs script that generated it (image paths are local)
scripts/
  seed_demo_data.py            Seeds the fictional demo suppliers
```

## Setup notes

- The Apex classes were developed in a Salesforce Developer Edition org. Deploy them with the Salesforce CLI or the Developer Console.
- `LocalLinkGroqRanker` calls an external model through the Named Credential `Groq_API`. The API key lives in the External Credential and is never stored in code.
- The Telegram bot token and the Make.com connections are configured in Make. They are not part of this repository.

## Author

Abdelhamid Saidi, engineering student at FST Settat. [GitHub](https://github.com/AbdelhamidSaidi) · [LinkedIn](https://www.linkedin.com/in/abdelhamidsaidi)
