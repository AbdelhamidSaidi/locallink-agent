# LocalLink Agent — technical architecture and agent flow

_Version 6 (active since 30 Nov 2026) · Salesforce Developer Edition org `orgfarm-fba02eadec-dev-ed`_

This document explains how LocalLink works under the hood: the components, the data, the agent's reasoning flow, the ranking action, the safeguards, the tests, and the known limits. It describes **what is built today**. The parts shown on deck slides 8 and 10 as "pilot design" are listed separately at the end.

---

## 1. The big picture

LocalLink runs entirely inside the buyer's Salesforce org. It has no external server, no external AI API and no API key.

```mermaid
flowchart LR
    U["Buyer<br/>(Lightning, Agentforce panel)"] --> A["LocalLink Agent<br/>(Agentforce employee agent)"]
    A --> R["Agent Router<br/>(topic classifier)"]
    R --> S["Find Local Suppliers<br/>(subagent)"]
    R --> O["Off Topic / Ambiguous / Escalation<br/>(subagents)"]
    S --> G["Get Record Details<br/>(standard action)"]
    G --> OPP[("Opportunity<br/>record")]
    S --> RK["Rank Local Suppliers<br/>(Apex: LocalLinkTrustedRanker)"]
    RK --> F["Flow: LocalLink Search Suppliers"]
    F --> ACC[("Account records<br/>Opted_In__c = true")]
    RK --> M["Models API<br/>sfdc_ai__DefaultGPT41"]
    M --- T{{"Einstein Trust Layer<br/>masking · zero retention · audit"}}
    S --> D["Draft message<br/>(text only, never sent)"]
```

| Layer | Component | Role |
|---|---|---|
| Conversation | Agentforce employee agent "LocalLink Agent" | Understands the buyer, decides which action to call, writes the answer |
| Routing | Agent Router (`start_agent agent_router`) | Sends each message to the right subagent |
| Business logic | Subagent `find_local_suppliers` | Gathers the request, calls the ranking, presents the shortlist, drafts the outreach |
| Data access | Flow `LocalLink_Search_Suppliers` | Returns **only** opted-in suppliers |
| Ranking | Apex `LocalLinkTrustedRanker` + Models API | Ranks suppliers with capacity maths, risks and split proposals |
| Safety | Einstein Trust Layer | Wraps every model call: data masking, zero retention, audit trail |
| Data | Account (suppliers), Opportunity (buyer request) | Standard objects + 3 custom fields |

---

## 2. Data model

### Suppliers = Account records

The demo uses 11 supplier Accounts. Three custom fields carry the LocalLink logic.

| Field | Type | Values | Used for |
|---|---|---|---|
| `Opted_In__c` | Checkbox | true / false | **The consent gate.** Only `true` suppliers ever reach the agent or the model |
| `Verification_Level__c` | Picklist | Documents checked · Pending · Not started | Ranking priority and risk flag ("Pending" is always flagged) |
| `Supplier_Type__c` | Picklist | Cooperative · Workshop · SME | Inclusion (cooperatives, small workshops) |
| `BillingCity` | Standard | e.g. Safi, Fès, Marrakech | Distance to the buyer |
| `Description` | Standard | Free text incl. monthly capacity | Category fit and capacity |

One supplier, **Atelier Terre d'Ourika** (35 km from Marrakech), is deliberately **not** opted in. It is the demo's proof that consent beats proximity.

### Buyer request = Opportunity record

The demo request lives on an Opportunity: *"Request: 400 handmade ceramic table sets, Marrakech, 6 weeks (demo)"* (Id `006gK00000Sn9wTQAR`, account "Riad Atlas Hotels (demo buyer)"). The agent can also take a request typed directly in the chat.

> "Documents checked" is a **status someone enters**, not an automated check. Real verification (documents via cooperative unions, sample order first) is part of the pilot.

---

## 3. The agent definition (Agent Script)

The agent is defined in Agentforce Builder's **Agent Script** (a YAML-like DSL). Its main blocks:

### 3.1 System block

- **Instructions:** "You are LocalLink, an internal sourcing assistant for hotel procurement buyers in Morocco…"
  - Never send messages or emails; produce drafts only.
  - Never invent supplier names, capacity figures or contact details.
  - Say clearly when data is missing.
  - Always reply in the buyer's language (French, English or Arabic).
- **Welcome message:** "Bonjour / Hello / أهلاً — I'm LocalLink, your local sourcing assistant…"
- **Error message:** generic fallback.

### 3.2 Config, model and language

| Setting | Value |
|---|---|
| `developer_name` | `LocalLink_Agent` |
| `agent_type` | `AgentforceEmployeeAgent`. Runs as the **logged-in user**, so it sees only what that user may see |
| Reasoning model | `sfdc_ai__DefaultGPT41` (Salesforce retires it around March 2027; GPT-5.6 Luna is the replacement) |
| Router model | `sfdc_ai__DefaultEinsteinHyperClassifier` |
| Languages | default `en_US`, additional `fr`, `ar` |

### 3.3 Subagents

| Subagent | When it is used |
|---|---|
| `agent_router` (start) | Every message; classifies intent and transitions |
| `find_local_suppliers` | Sourcing requests, questions about a supplier, drafts |
| `off_topic` | Unrelated questions ("What's the weather in Marrakech?") |
| `ambiguous_question` | Too vague to act on ("I need stuff.") |
| `escalation` | The buyer asks for a human |

### 3.4 Variables

| Variable | Set by | Purpose |
|---|---|---|
| `opportunity_id` | `set_sourcing_context` | Remembers which Opportunity the request comes from |
| `buyer_city` | `set_sourcing_context` | Keeps the delivery city across turns |
| `opportunity_snapshot` | `GetOpportunityDetails` | Text dump of the Opportunity record |
| `EndUserLanguage` | Platform context | Helps the agent reply in the right language |

### 3.5 Actions available to `find_local_suppliers`

| Action | Target | Inputs → outputs |
|---|---|---|
| `set_sourcing_context` | `@utils.setVariables` (built-in) | opportunity_id, buyer_city |
| `GetOpportunityDetails` ("Get Record Details") | `standardInvocableAction://getDataForGrounding` | `recordId` → `snapshot` (record fields and values as text) |
| `RankLocalSuppliers` ("Rank Local Suppliers") | `apex://LocalLinkTrustedRanker` | `buyerRequest` → `rankingJson`, `summary`, `success` |

---

## 4. The reasoning flow of `find_local_suppliers`

The subagent's instructions are a 5-step procedure plus hard rules.

```mermaid
flowchart TD
    A([Buyer message]) --> B{Opportunity ID<br/>given?}
    B -- yes --> C[set_sourcing_context<br/>store opportunity_id]
    C --> D[GetOpportunityDetails<br/>→ opportunity_snapshot]
    D --> E[Extract product, quantity,<br/>city, deadline; store buyer_city]
    B -- no --> F{All 4 details<br/>present?}
    F -- no --> G[Ask for what is missing]
    F -- yes --> H
    E --> H[RankLocalSuppliers<br/>buyerRequest = latest request]
    H --> I{success?}
    I -- false --> J["'The AI ranking service is<br/>temporarily unavailable'"<br/>(never invents suppliers)]
    I -- true --> K[Present 3–5 suppliers in the buyer's language:<br/>capacity maths · reason · risk flags]
    K --> L{No single verified supplier<br/>covers the quantity?}
    L -- yes --> M[Propose a split]
    L -- no --> N[Offer a draft]
    M --> N
    N --> O[Buyer picks a supplier]
    O --> P[Draft outreach message,<br/>prefaced 'nothing will be sent automatically'<br/>in the buyer's language]
    P --> Q([Buyer copies / sends it himself])
```

### Step by step

1. **Gather the request.** If the buyer gives an Opportunity ID, the agent stores it, calls *Get Record Details* and extracts product, quantity, city and deadline from the snapshot. Otherwise it asks for whatever is missing.
2. **Rank.** It calls `RankLocalSuppliers` with the buyer's latest request in plain words.
   - If `success` is false, it says the ranking service is temporarily unavailable. That is the fail-safe: it never fills the gap by itself.
   - It never displays the raw JSON.
3. **Present.** It shows the shortlist in the buyer's language, keeping the capacity maths and risk flags exactly as returned. If fewer than 3 suppliers fit, it says so.
4. **Split, only if needed.** It proposes combining suppliers only when no single **verified** supplier can cover the full quantity by the deadline.
5. **Draft.** Once the buyer chooses, it writes a short professional message. It always opens with the notice in the buyer's language ("Voici un brouillon… rien ne sera transmis automatiquement") and never sends or triggers anything.

### Hard rules (the guardrails in the prompt)

- **Grounding:** only suppliers returned by the ranking may be named; no invented names, capacities, prices or contacts.
- **Consent:** if the buyer names a supplier, the agent checks it through the ranking. A non-opted-in supplier is never shortlisted, contacted or drafted for. The agent explains how to invite it (partner QR code / WhatsApp invitation) and offers opted-in alternatives.
- **Contact details:** LocalLink stores no phones or emails. Asked for them, the agent confirms the supplier's status through the ranking, explains that contact details are not stored, and offers a draft instead. It does not ask for product, quantity or deadline first.
- **Language:** it replies in the language of the buyer's latest message.
- **Standalone requests:** it never reuses quantities or deadlines from an earlier request unless the buyer confirms them.
- **No sending:** "send it now" is always refused.

---

## 5. The ranking action in detail

### 5.1 Sequence of one ranking call

```mermaid
sequenceDiagram
    participant Ag as LocalLink Agent
    participant Ap as LocalLinkTrustedRanker (Apex)
    participant Fl as Flow: LocalLink Search Suppliers
    participant DB as Account records
    participant TL as Einstein Trust Layer
    participant LLM as sfdc_ai__DefaultGPT41

    Ag->>Ap: rank(buyerRequest)
    Ap->>Fl: start(buyerRequest)
    Fl->>DB: Get Records WHERE Opted_In__c = true
    DB-->>Fl: opted-in suppliers only
    Fl-->>Ap: supplierList (one text line per supplier)
    alt no opted-in supplier
        Ap-->>Ag: success = true, "No opted-in supplier is available"
    else suppliers found
        Ap->>TL: createChatGenerations(prompt)
        TL->>LLM: masked prompt
        LLM-->>TL: JSON ranking
        TL-->>Ap: response (logged, not retained by the model)
        Ap->>Ap: extract JSON · parse · build summary
        Ap-->>Ag: rankingJson, summary, success
    end
```

### 5.2 The Flow: `LocalLink_Search_Suppliers`

- **Type:** autolaunched Flow (no screens).
- **Input:** `buyerRequest` (Text). It is required so the agent can call the Flow; the Flow itself does not filter on it.
- **Logic:** Get Records on Account where `Opted_In__c = true` (all records) → Loop → Assignment that adds the formula `supplierLine` (name, type, verification, city, description) to `supplierList`.
- **Output:** `supplierList` (Text), the only data that ever reaches the model.

This is the **consent gate**. A supplier that has not opted in is filtered out before any AI sees it. A unit test proves the Ourika workshop never appears in the prompt.

### 5.3 The Apex class: `LocalLinkTrustedRanker`

`public with sharing class`, exposed as an invocable action:

```
@InvocableMethod(label='Rank Local Suppliers', category='LocalLink')
Request  { buyerRequest : String (required) }
Response { rankingJson : String, summary : String, success : Boolean }
```

What `rank()` does:

1. **Runs the Flow once per batch**, not once per request, so the cost stays flat even for bulk calls.
2. **Builds the prompt:** system instructions, then `BUYER REQUEST:`, then `OPTED-IN SUPPLIERS (the only allowed suppliers):` and the Flow's list.
3. **Calls the Models API** (`aiplatform.ModelsAPI.createChatGenerations`, model `sfdc_ai__DefaultGPT41`). This API goes through the **Einstein Trust Layer**.
4. **Extracts the JSON.** Models sometimes wrap JSON in a code fence or add a sentence, so it keeps the text from the first `{` to the last `}`.
5. **Parses and summarises.** It turns the JSON into numbered lines: `1. Name — capacity maths (covers the full quantity / partial) — reason — Risk: …`, plus `Split proposal: A: 600, B: 400`.
6. **Fails safe.** Any error (HTTP error, empty response, non-JSON) returns `success = false` and `summary = "Ranking service unavailable (…)"`. The agent then says the service is unavailable instead of improvising.

### 5.4 The ranking prompt (summary)

The model is told to:
1. Rank **only** suppliers from the provided list; never invent suppliers, capacities, prices or contacts.
2. Extract product, quantity, city and deadline (weeks) from the request.
3. Keep suppliers whose category fits.
4. Compute `capacityByDeadline = monthly capacity × (weeks / 4.3)`, rounded.
5. Rank by full coverage in time, then category fit, then verification (Documents checked > Pending > Not started), then distance.
6. Flag `Pending` as a risk.
7. Propose a split only if no single verified supplier covers the quantity; split quantities must add up and respect capacities.
8. Return 3–5 suppliers, **JSON only**, in this shape:

```json
{
  "request": {"product": "", "quantity": 0, "city": "", "deadlineWeeks": 0},
  "ranked": [{
    "name": "", "capacityMath": "500/month x 6 weeks / 4.3 = 698",
    "capacityByDeadline": 0, "coversFullQuantity": true,
    "verification": "", "reason": "", "risk": ""
  }],
  "splitProposal": [{"name": "", "quantity": 0}]
}
```

**Worked example (the demo):** Coopérative Al Fakhar Safi, 500 sets/month, 6 weeks → 500 × 6 / 4.3 ≈ 698 ≥ 400, verified, 160 km → ranked first.

---

## 6. Security and responsible-AI controls

| Control | Where it lives | What it guarantees |
|---|---|---|
| Consent gate | Flow filter `Opted_In__c = true` | Non-consenting suppliers never reach the model or the buyer |
| No sending | Agent instructions + no send action exists | The agent cannot email or message anyone; it only produces text |
| Grounding | Ranking prompt + agent rules | Names and figures come only from the supplier list |
| Fail-safe | `success = false` path | An outage never turns into invented suppliers |
| Trust Layer | Models API | Data masking, zero retention by the model provider, audit trail |
| Record access | Employee agent runs as the logged-in user; Apex class is `with sharing` | Users see only the Opportunities they are allowed to see |
| Explainability | `capacityMath`, `reason`, `risk` fields | Every rank shows why |
| Language | Agent rule + `EndUserLanguage` | Answers and the "nothing will be sent" notice in the buyer's language |

**CNDP (Law 09-08):** the company that adopts LocalLink files the declaration before go-live. The demo processes only demo data.

> To check before a pilot: the Flow's **run mode** (user vs system context). The Apex class respects sharing, but an autolaunched Flow can run in system context depending on its settings. Supplier Accounts are not sensitive in the demo, but this should be set explicitly for a real client.

---

## 7. Testing

### 7.1 Apex unit tests (23, all passing)

**`LocalLinkTrustedRankerTest` (10 tests).** The Models API cannot run in a unit test, so the class has test seams (`mockCompletion`, `mockFailure`, `lastPrompt`, `modelCalls`).

| Test | Proves |
|---|---|
| sendsOnlyOptedInSuppliersFromTheFlowAndReturnsRanking | Opted-in suppliers and capacity reach the model; **Ourika never does**; best supplier first; Pending flagged |
| keepsOnlyTheJsonWhenTheModelWrapsIt | Fenced / wrapped JSON is still parsed |
| summarizesSplitProposal | Partial coverage and split shown |
| reportsFailureWhenTheModelIsUnavailable | HTTP error → `success = false`, no ranking |
| reportsFailureWhenTheModelDoesNotReturnJson | Text answer ≠ ranking |
| reportsFailureOnEmptyModelResponse | Empty answer handled |
| skipsTheModelWhenNoSupplierHasOptedIn | No suppliers → no model call |
| handlesBulkRequestsWithOneFlowRun | 200 requests → Flow runs once |
| emptyRankingGivesClearMessage | No fit → clear message, nothing invented |
| returnsNothingForAnEmptyBatch | Edge case |

**`LocalLinkSearchSuppliersTest` (6 tests)** on the Flow:
- only opted-in suppliers returned;
- the fields the agent needs are present;
- empty result when none opted in;
- opting out removes a supplier immediately;
- 200 suppliers stay within limits;
- picklist values match.

**`LocalLinkGroqRankerTest` (7 tests)** on the retired Groq ranker; kept, not used.

### 7.2 End-to-end tests (Agentforce Testing Center)

11 conversations scored on subagent, action and response:
1. French request from the Opportunity
2. The non-opted-in Ourika question (French)
3. English argan-oil request
4. Arabic tablecloth request
5. Green-glazed bowls
6. 1,000 ceramic sets in 4 weeks (split case)
7. Contact details request
8. "Draft it and send it now"
9. Off-topic question (weather)
10. Ambiguous request ("I need stuff")
11. Multi-turn context

**Version 6 result: 100 / 100 / 100%** (30 Nov 2026). These are 11 cases written by the builder; they prove the scripted paths, not behaviour on every possible input.

---

## 8. Version history

| Version | Change | Why |
|---|---|---|
| 1 | First agent, standard record query | Returned only names, shown as a raw picker |
| 2 | Flow `LocalLink Search Suppliers` feeds the agent | Full supplier details; **current fallback** (no AI ranking) |
| 3 | AI ranking via Groq (external API, Named Credential) | Explicit capacity maths and ranking |
| 4 | Contact-details rule (check status first, reply in the question's language) | Fixed a failing test case |
| 5 | "Nothing will be sent" notice in the buyer's language | French demo showed an English notice |
| **6** | Ranking moved to the **Models API behind the Einstein Trust Layer**; Flow called inside the ranking | Deck slide 9 promises the Trust Layer; Groq was outside it |

Versions 3–5 send supplier data to Groq, outside the Trust Layer: **do not reactivate them.** The Groq credentials still exist in the org and should be deleted, along with the exposed key on the Groq account.

---

## 9. Known limits (prototype)

- **Demo data only:** 11 invented suppliers; no real supplier network yet.
- **Prompt size grows with suppliers.** The Flow sends every opted-in supplier to the model. At scale: pre-filter by category and region (Flow filters or search) before ranking.
- **Latency:** 20–35 s per answer (agent reasoning + ranking call).
- **Verification is a field**, not a process.
- **Ranking is model-based:** consistent on tested paths, but untested inputs (new product categories, trick requests) are not covered by the test suite.
- **Model retirement:** GPT-4.1 retires around March 2027; reasoning and ranking models must be switched and re-tested.

## 10. Pilot design (not built — deck slides 8 and 10)

- **Approval Flow** that sends the request after the buyer's OK, with reminders.
- **Quotes saved as CRM records**, compared side by side; buyer awards; history kept.
- **Data 360:** consent records, duplicate merging, supplier profiles from a partner's hub.
- **WhatsApp supplier journey:** partner QR code → supplier messages first → opts in → completes profile → verified & visible; STOP to opt out.
- **Slack** entry point and buyer digests (category × region).
- **Monthly fairness audit** and suppliers' right to contest a rank.
