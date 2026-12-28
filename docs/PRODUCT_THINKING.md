# Product thinking guide

How GStock decides **what to build, for whom, and why** before a specification or
a screen exists. Use this with:

- `docs/DESIGN_GUIDELINES.md` — visual, interaction and accessibility authority.
- `docs/WORKFLOW.md` — the four priority boxes (`Sell now`, `Run the shop`,
  `Quick interruptions`, `Later`).
- `docs/USER_RESEARCH.md` — personas, ranked findings, usability-test plan and
  competitor lessons.
- `docs/DECISIONS.md` — decisions already made; add new ones at the bottom.

When a generic product idea conflicts with GStock's committed constraints
(warm paper, flat surfaces, 60-30-10 blue accent, four-module dashboard,
integer paise, append-only stock ledger, no ads or loans), GStock wins.

## 1. Product stance

GStock exists to do one job well: **record a sale before the customer walks
away, and keep the shelf count truthful**. Everything else is support.

- Build for real Indian shop counters, not demo data: thousands of SKUs, mixed
  literacy, Android phones in bright or dim light, interruptions, cash + UPI,
  family and staff sharing one business, two-outlet owners who are not always
  present.
- Evidence comes before specification. A feature request is a hypothesis until
  observed at a counter or measured in the product.
- The smallest honest change that solves the observed problem wins. A new
  control must earn its place in navigation, attention and maintenance.
- Never fabricate research. Mark assumptions as assumptions and validate them
  with real people before betting roadmap on them.

## 2. Product workflow gates

Run these gates in order. A PRD, pilot or build starts only after gates 1–8 are
written down briefly. A gate may be skipped only with an explicit owner note.

### Gate 1 — Context and stakes

Write one paragraph: who is at the counter, what device and language they use,
what else is happening (rush, interruptions, staff), what money or stock is at
risk, and what they do today instead.

### Gate 2 — Problem framing and JTBD

Use a job story, not a feature wish:

> **When** [situation], **I want to** [motivation], **so I can** [expected
> outcome].

Name the job performer, trigger, current workaround, and cost of failure (lost
sale, wrong price, oversell, stock that exists only on paper, customer
embarrassment, owner mistrust).

### Gate 3 — Users and Jobs-to-be-Done

Pick **one primary persona** from `docs/USER_RESEARCH.md` (kirana, hardware,
stationery, garments, two-outlet supermarket). State the secondary persona and
why the design still works for them. "Everyone" is not a persona.

### Gate 4 — Evidence at the counter

Collect at least one of: counter observation notes, interview verbatims,
support/WhatsApp complaints, usability-test clips, receipts/timings, or product
analytics. Write what was observed separately from what was inferred.

Anti-fabrication rules:

- Quote only real notes; never invent a participant, quote, percentage or
  "studies show".
- Label every claim `[Observed]`, `[Reported]` or `[Assumption]`, with source
  and date where possible.
- State confidence (high / medium / low) and what evidence would change the
  decision.
- Report disconfirming evidence and segments where it failed, not only wins.
- Personas in `docs/USER_RESEARCH.md` are working hypotheses built from shop
  types and the product audit; they are not read out as interview findings.
- If evidence is thin, say so and choose a smaller test instead of inventing
  certainty.

### Gate 5 — Journey map

Map the current and proposed path end to end:

```
trigger → find/scan → check price & stock → add → review bill → save bill
→ record payment / credit direction → confirm bill → handle interruption/error
```

Mark moments of trust, dead ends, extra taps, memory load, words a user may not
know, and places where a draft or stock count can be lost.

### Gate 6 — Outcome and guardrails

State the primary outcome metric, a leading indicator, and guardrails. Example:

- Outcome: more sales recorded accurately at the counter; less time per bill.
- Leading: search-to-add success, fewer abandoned searches, fewer product
  page opens just to see price/stock.
- Guardrails: no oversell, no lost cart on interruption, no wrong outlet, no
  hidden price/discount, no accidental destructive action, 200 % text works.

### Gate 7 — Opportunity solution tree and options

```
Desired outcome
├── Opportunity (observed pain)
│   ├── Solution A (smallest honest test)
│   ├── Solution B
│   └── Do nothing / keep current workaround
└── Opportunity ...
```

Generate at least two viable options and one explicit "do nothing". Prefer the
smallest option that tests the riskiest assumption, not the most impressive
mock-up.

### Gate 8 — Prioritisation and explicit Won't-haves

- Rank by impact on the core job, confidence in evidence, effort and risk.
- Do **not** use fake precision. RICE/ICE scores are guides: use bands (high /
  medium / low) or state inputs as rough ranges; 7.4 vs 7.1 is noise.
- Write the **Won't-haves** and non-goals in the same breath as the scope. Name
  what will not be built now, what stays manual, and what would promote it
  later.
- Place the work in the four boxes in `docs/WORKFLOW.md` and in Now / Next /
  Later below. A Box 4 item is not "almost now".

### Gate 9 — Smallest honest test

Choose a pilot, prototype, concierge test or instrumented release with:

- a hypothesis and success threshold written before launch;
- a kill/stop criterion;
- a rollback path (usually the existing flow stays available);
- a named owner and review date.

### Gate 10 — PRD and pilot

A PRD fits on one or two pages: problem + evidence, primary persona/JTBD, scope
and **Won't-haves**, flows and states (loading, empty, error, offline, 200 %
text), money/stock wording, success metrics/guardrails, rollout and open
risks. Save to `docs/prd/<slug>.md` unless an issue is requested. Pilot with a
small set of shops before a broad rollout; record what changed after the pilot.

## 3. Feature-bloat and dark-pattern gates

Reject or redesign any proposal that fails these checks:

- **No ads, no loans, no credit scoring, no paid ranking.** Never sell shop or
  customer data, never nudge a shopkeeper toward a loan or insurance product,
  and never interrupt a bill with an ad.
- **No super-app bloat.** No mini-programs, recharges, cabs, social feeds,
  games or storefront builders inside the till path. If it is not selling or
  running the shop, it is Box 4 at best.
- **One job per surface.** A new control must replace, merge or remove
  something, or prove it belongs to the core job. The dashboard stays four
  modules; navigation stays small; settings do not leak onto Home.
- **No fake urgency or scarcity** ("only 2 left" unless it is real stock),
  no fake discounts, no hidden fees, no pre-ticked consent, no trick default.
- **No forced onboarding or lock-in.** Drafts, catalogue and bills stay
  readable/exportable; users can leave without a maze. Human help is a valid
  recovery path.
- **No manipulative gamification.** No streaks, badges, shame, loss-framed
  countdowns, loot boxes or childish mascots. A short cash-sale confirmation
  may celebrate the sale, but must respect reduced motion and never gate work.
- **No notification spam.** Every message is either needed at the counter or
  requested by the owner.
- **Uncertainty is shown honestly.** Loading, checking, failed sync and
  unknown stock never masquerade as zero or success.

## 4. Low-literacy and older-user checklist

Apply this to every sale-path change:

- **Visible labels:** every field and icon-only control has a persistent
  visible label and an accessible name; placeholders are examples, not labels.
- **Plain shop words:** use the terminology table below. Avoid "SKU",
  "inventory", "dashboard", "record", "entity", "sync", "transaction".
- **Recognition over recall:** show what is needed in place — product name,
  pack/size/unit, price in ₹, stock at the chosen outlet, outlet name, cart
  count. Do not force opening each product to compare.
- **Forgiving search:** partial words, multi-word queries in any order, ignore
  case and punctuation; show exact barcode matches first. When nothing
  matches, say so plainly and offer `Clear search` and `Add product`.
- **Show money and stock clearly:** `₹1,500 per pc`, `In stock: 3 pc at Main
  Road`, `Low stock: 3 pc at Main Road`, `None at Main Road`. Words carry the
  state; colour is never the only signal.
- **Explicit money direction:** write who pays whom and whether money moved.
  Never use a bare `+`/`-` sign or colour for owed/paid direction.
- **Preserve drafts:** interruptions happen mid-bill. Basket and form drafts
  survive navigation, app backgrounding and restart where scoped; never clear
  work silently. Confirm before discarding typed work or removing a basket.
- **Respectful adult tone:** short, calm, sentence-case instructions. No
  baby talk, sarcasm, shame, childish icons or "oops". Errors name the problem
  and the next action.
- **Large targets and text:** 48 × 48 px minimum targets; text survives 200 %
  scaling without clipping or essential ellipsis; long names wrap; restack
  rows rather than squeezing.
- **Older users:** clear contrast (AA), predictable navigation with named
  destinations, fewer simultaneous choices, no reliance on gesture-only
  actions, keyboard focus visible on web, and a visible way back.
- **Offline and human help:** if the network drops, say what is saved and what
  is pending; offer retry and a human/WhatsApp support path. Never show a
  spinner forever or claim success before saving.

## 5. Money clarity rules

- Always write amounts as `₹` with Indian grouping (`formatPaise`), using paise
  only when non-zero. Always pair a price with its unit: `₹150 per pc`,
  `₹40 per kg`.
- State direction in words: `You received ₹500` / `You paid ₹200` /
  `Customer paid ₹500` / `₹200 pending`; for credit ledgers use `Owes you` and
  `You owe`, never an unlabelled balance.
- Bills distinguish **Total**, **Paid**, **Pending** and **Cancelled**. A
  cancelled sale says `Cancelled` in words; a discount is shown as its own
  adjustment, never hidden in line maths.
- Receipts and bills print stored sale facts (stored total, line price, tax),
  never a fresh sum from today's catalogue.
- Confirm destructive or money-moving actions by naming the action and amount;
  keep the confirmation in plain language.
- Do not show false precision: use whole rupees or display paise only when
  they exist; do not invent decimals or percentages a shop did not enter.

## 6. Terminology table

Preferred shop-facing vocabulary. Use it in new copy and research; do not
rename screens piecemeal — migrate labels with redirects/tests in one tracked
increment.

| Concept | Preferred shop word | Avoid / internal term | Notes |
|---|---|---|---|
| Landing after sign-in | **Home** / **Today** | Dashboard | "Today" for daily numbers; "Home" for the page |
| Products and shelf | **Stock** | Inventory, catalogue (internally fine) | "Stock" for counts; "Products" when editing names/prices |
| Starting a sale | **New bill** | Cart, basket, sale screen | Tapping adds items to the bill |
| Completing a sale | **Save bill** | Record sale, checkout | The bill is saved, receipt follows |
| Sales and reports | **Money & sales** / **Hisab** | Reports, analytics | Use `Hisab` where the audience expects it |
| Business settings | **Shop** | Business, tenancy, tenant | Outlets can be "shops" when the owner runs more than one |
| Restock planning | **What to buy** | Restock plan, procurement | Plain question, plain list |
| Stock movements | **Stock history** | Stock ledger, movements | Shows what came in, went out, was damaged |
| Sales history | **Past bills** | Sales history, transactions | Searchable/reprintable including cancelled |
| Customer credit | **Owes you** / **You owe** | Receivable, payable, balance | Only if/when Udhar ships; direction always explicit |

Keep the old labels in code comments where they explain database names; change
UI copy through the shared terminology table, not ad-hoc synonyms.

## 7. User research and case-study method

- Recruit 5–8 shops per target segment; visit at the counter during real
  trading hours where safe and consented.
- Observe before asking: record the sequence of taps, words read aloud,
  hesitations, notebook/calculator workarounds, interruptions and who helps
  whom.
- Ask about the last real sale, not hypothetical future features ("Show me how
  you billed the last 3 items").
- Capture verbatims exactly; do not clean them into marketing claims. Note
  language, device, lighting and who else was present.
- Synthesise into observations → interpretation → implication → confidence;
  look for disconfirming cases. Update the ranked findings in
  `docs/USER_RESEARCH.md` and the roadmap; keep raw notes with consent and
  anonymised IDs.
- Case-study format: context, job, what they did before, what changed, what
  still hurts, verbatim quote, decision made. Never publish a case study that
  was not actually run.
- Run the counter usability plan in `docs/USER_RESEARCH.md` before major
  navigation, terminology, pricing or money changes.

## 8. Metrics

**North Star:** bills recorded accurately at the counter (completed,
correct outlet and stock, no later cancellation/void).

Track only what changes a decision:

| Type | Metric | Target direction |
|---|---|---|
| Core outcome | Median time from opening search to adding a product | Down; under ~10 s on phone |
| Core outcome | Search success rate (query leads to Add or product open) | Up; fewer no-result exits |
| Core outcome | Bills saved per active shop per day | Up; fewer abandoned drafts |
| Trust | Wrong-outlet or oversell/cancelled-bill rate | Down; zero silent oversell |
| Stock truth | Stock movements reconciled to physical count | Up; fewer unexplained variances |
| Adoption | Shops recording a bill in week 1 and week 4 | Up; owner + staff usage |
| Low-literacy | Task success unaided at 200 % text and in first language pilot | Up; zero clipping |
| Guardrails | Destructive actions without confirmation; errors shown as raw text | Zero |

Avoid vanity metrics (sign-ups, page views, time-in-app). Do not add analytics
that records customer names, phone numbers or free-text notes.

## 9. Now / Next / Later roadmap

Derived from the current product audit, code and research hypotheses. Revisit
after each usability round; dates are not promises.

### Now (current track / next few weeks)

- Search quality for thousands of SKUs: token/multi-word, order-independent,
  punctuation/case-insensitive name/barcode search with exact-barcode priority
  (shipped in this track in `productMatchesQuery` / `productSearchScore`).
- Search results show shop facts before opening: name (wraps), price in ₹,
  unit, stock state at the chosen outlet; `Selling from <outlet>` context;
  `Clear search` / `Add product` recovery; result cap for large catalogues.
- Finish design-audit fixes already landed (empty states, error copy, 200 %
  text, contrast, focus).
- Shipped in this track: Finance hub with customer udhaar khatas (credit
  sales, deposits with method, bill payments), supplier payables and stock
  purchases (paid now, on credit, voiding), employee expenses with owner
  approval, and idempotent money writes. Research validation of these flows
  remains open.
- Run usability test round 1 (`docs/USER_RESEARCH.md`) with 5–6 counter staff;
  record evidence for pricing, terminology and offline pain.
- Replace technical sale-path words with the terminology table after testing
  comprehension; keep routes stable.
- Confirm product aliases/search fields needed for kirana/hardware naming
  (current `Product` has no alias/SKU field; add with evidence, not by guess).

### Next (4–12 weeks)

- **Pricing simplification:** current per-product Margin vs Discount with
  MRP/GST/margin/discount is the highest setup barrier for low-literacy
  owners. Prototype guided presets (`Simple price & cost` / `MRP + tax`) while
  keeping stored computed prices compatible with existing pricing rules.
- **Localisation:** Hindi and other shop languages for sale/search/stock
  vocabulary; Unicode-aware search tokenisation (currently search normalises
  ASCII letters/digits only) and translated error/empty states.
- **Offline resilience:** local-first catalogue/stock read cache and queued
  save-bill with explicit pending/synced wording; current Supabase dependency
  blocks sales on weak shop networks.
- **Named-label navigation at large text / older users:** large-text mode
  currently drops text labels in the phone tab bar; test a named, scrollable
  or two-row alternative.
- **Scale for 8,000 SKUs:** move inventory/search filtering to indexed/server
  query or virtualised list with aliases; current product search loads the
  full catalogue client-side and caps drawing at 50 rows.
- **Counter clarity:** UPI/cash tendered & change, multi-line delivery note or
  compliant GST invoice when evidence shows shops need it (current receipt is
  a cash slip), explicit payment status, printed/written unit clarity.

### Later (12+ weeks, or after evidence)

- **Udhar (credit ledger)** baseline shipped in this track as a Box 2 Finance
  section with `Owes you` / `You owe`, customer khatas, deposits and bill
  payments; respectful reminders and deeper credit reporting remain later.
- **Supplier purchases/payables** baseline shipped (suppliers, purchases,
  paid-now/on-credit, payments, voids); advanced purchase ordering/returns and
  three-level reorder policy; variant matrix for garments/sizes; stocktake
  mode; exports/backups; remembered filters; business settings remain later.
- Optional human-help onboarding (WhatsApp/phone setup) and counter/tablet
  mode for two-outlet supermarkets.
- Advanced reporting only when a real owner decision is waiting on it.

### Explicitly not doing

Ads, loans/credit scores, paid product ranking, super-app services, social
feeds, streak/badge gamification, auto-playing decorative motion, hidden fees,
or shipping features that break the four-module home and four-box workflow.

## 10. Sources

Used as frameworks and checklists; adapted to shop-counter evidence, not copied
as scripts:

- `product-on-purpose/pm-skills` — product discovery structure, problem
  framing, PRDs and prioritisation hygiene.
- `Uxcel-Lab/product-skills` — product thinking, JTBD and outcome-led
  definition.
- `phuryn/pm-skills` — PM workflows, research synthesis and roadmap framing.
- NN/g (Nielsen Norman Group) — usability heuristics, think-aloud testing,
  journey maps and error prevention.
- W3C COGA (Cognitive and Learning Disabilities Accessibility) — plain
  language, visible labels and recognition over recall.
- ICTworks — digital tools for low-literacy and last-mile users.
- Google Next Billion Users (NBU) — emerging-market device, language and
  low-bandwidth realities.
- IDEO Digital Confidence — building confidence and trust for new digital
  users.
- Competitor learnings (Vyapar, myBillBook, Khatabook, OkCredit, Dukaan AI,
  QueueBuster) — see `docs/USER_RESEARCH.md` for cautions and GStock's
  differentiated stance: no ads/loans, no super-app bloat, offline/human help
  expectations, counter mode.
