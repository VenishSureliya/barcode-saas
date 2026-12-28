# User research and usability plan

Working research reference for GStock. All product decisions cite evidence;
where evidence is still thin it is labelled as a hypothesis to validate, never
presented as an interview finding.

Related: `docs/PRODUCT_THINKING.md` (workflow, anti-fabrication rules,
terminology), `docs/DESIGN_GUIDELINES.md` (design authority),
`docs/WORKFLOW.md` (four priority boxes).

## 1. Evidence status and method

These personas are synthesised from the shop segments GStock targets, the
current product audit (code, screens, SQL and tests as of December 2026) and
public competitor patterns. They are **working hypotheses** for counter
research, not fabricated interviews.

Evidence tags used below:

- `[Observed: audit]` — verified in the product code/screens/tests.
- `[Reported: public pattern]` — public competitor or ecosystem pattern, to be
  confirmed locally.
- `[Assumption]` — must be tested with real shops before roadmap commitment.

Field method: 5–8 consented shops per segment, visited at the counter during
trading hours; observe real bills, ask about the last real sale, capture
verbatims and device/language/lighting context, never lead with feature demos.
Synthesise into observations → interpretation → implication → confidence.

## 2. Personas

### Persona A — Kirana / general store owner

- **Size:** ~4,000 SKUs; one shop or a family-run shop; owner and one helper.
- **Device / language:** mid-range Android phone, often Hindi or regional
  language first, some English; low-to-medium print literacy; calculator and
  paper notebook nearby.
- **Goals:** bill the next customer in seconds; stop stock leakage; know what
  to reorder; track customer credit (udhar) without awkward reminders.
- **Context:** busy evening rush, noisy counter, customers waiting, cash + UPI,
  interruptions mid-bill, fluctuating network.
- **Scenario:** A customer keeps two items and asks for "Dettol 500". The
  owner searches while another customer asks a price. They must see the pack
  size, price and stock without opening the product, add it, and finish the
  bill after the interruption.
- **Friction evidence:**
  - `[Observed: audit]` Multi-word/order-dependent search previously required
    an exact contiguous name substring; "dettol 500" did not find "Dettol
    Antiseptic 500 ml". Fixed in this track with token search; verify with
    real vocabulary and aliases.
  - `[Observed: audit]` Search results previously hid price and stock; seller
    had to open each product. Now rows show price, unit and outlet stock.
  - `[Observed: audit]` UI uses technical words (`Dashboard`, `Inventory`,
    `Cart`, `Record sale`, `Reports`) rather than shop words (`Home`, `Stock`,
    `New bill`, `Save bill`, `Hisab`).
  - `[Observed: audit]` Product pricing requires choosing Margin or Discount
    and understanding MRP, GST %, margin %, and selling/purchasing discount %.
  - `[Observed: audit]` No localisation; search tokenisation is ASCII only;
    network dependency on Supabase with no offline sale queue.
  - `[Assumption]` Longer result lists and small 12.5 px captions slow users;
    validate with the 200 % text probe and counter timing.

### Persona B — Hardware / pipes and fittings shop

- **Size:** ~6,000 SKUs; owner plus counter staff; contractor credit common.
- **Device / language:** Android phone/tablet at counter, English or Hindi;
  staff may have lower literacy than owner.
- **Goals:** find the exact specification fast (material, size, length),
  quote price, confirm stock by outlet, bill staff accurately.
- **Context:** variants differ by one word or number; names long and
  punctuation-heavy; customers ask for "1 inch pipe" or "6 metre PVC"; units
  vary (`pc`, `m`, `kg`, `box`).
- **Scenario:** Contractor asks for "PVC pipe 1 inch" in a 6 m length. The
  biller searches `1 inch pvc` or `pvc-pipe 1`, sees the matching variant's
  price per `m` and stock at the chosen outlet, adds 2, and checks the low
  stock warning before promising more.
- **Friction evidence:**
  - `[Observed: audit]` Exact name/spec matching was brittle; punctuation and
    word order broke results. Token search now handles this and ranks
    start-of-name matches above scattered words.
  - `[Observed: audit]` Long product names were ellipsized to one line; at
    200 % text essential variant information clipped. Now names wrap and rows
    restack.
  - `[Observed: audit]` Stock must be read at the chosen outlet; old rows did
    not mention the outlet name in search results. Now wording is
    `In stock: 3 m at Main Road` / `Low stock` / `None at Main Road` and the
    search surface names `Selling from <outlet>`.
  - `[Observed: audit]` Product entity has no aliases/SKU field; contractor
    shorthand ("half-inch elbow") needs aliases or category words later.
  - `[Assumption]` Staff need a quick way to see stock across another outlet
    before promising a transfer; validate in T5.

### Persona C — Stationery shop

- **Size:** ~2,500 SKUs; owner + helper; school-season spikes.
- **Device / language:** shared Android phone at counter; English/Hindi;
  mixed literacy; many small-value items.
- **Goals:** add many cheap items quickly, get pack/unit prices right (piece
  vs pack vs dozen), handle loose items without barcodes, exchange/return
  quickly.
- **Context:** long queues at school opening; small amounts; customers are
  children and parents; owner is interrupted often; loose pens/pencils have
  no barcode.
- **Scenario:** Parent buys 3 blue pens, 2 notebooks and a geometry box. The
  helper types `pen blue` (words reversed), checks price per piece, adds
  three, then a parent asks for an item not in the catalogue.
- **Friction evidence:**
  - `[Observed: audit]` Multi-word search was order-dependent; fixed in core
    and used by home/cart search and Inventory.
  - `[Observed: audit]` No-result state only said "No products match"; now
    offers `Clear search` and `Add product`, and the latter preserves the
    return path to dashboard/cart.
  - `[Observed: audit]` Unit is a single field (`pc`, `pack`, `dozen`) and
    search rows show `per <unit>`; pack size lives in the name, so copy
    conventions matter (`10 pc pack` vs `pack of 10`).
  - `[Observed: audit]` Add button was 48 px but small; search rows now give
    it a wider 48 px target and full-width action at large text.
  - `[Assumption]` Loose-item entry should be faster than creating a full
    product; validate whether `Add product` from no-results is enough or an
    ad-hoc line/quick-add is needed.

### Persona D — Garments / apparel shop

- **Size:** ~3,500 SKUs (sizes/colours multiply rows); owner + staff; often
  two floors or two shops.
- **Device / language:** Android phone/desktop web; English/Hindi;
  medium literacy.
- **Goals:** find style in the right size/colour, quote price after discount,
  move unsold seasonal stock, transfer between outlets, give a clear bill.
- **Context:** price negotiation, seasonal collections, dead stock, customer
  tries on and changes mind, staff need price confidence.
- **Scenario:** Customer asks for "blue shirt XL". Biller searches `shirt blue
  xl` (any order), checks stock and price, applies the real discount, then
  later the owner reviews dead stock and transfers stock to the other outlet.
- **Friction evidence:**
  - `[Observed: audit]` Variants are separate products in the catalogue; token
    search now matches words in any order (`shirt blue xl`), but there is no
    size matrix or variant grouping.
  - `[Observed: audit]` Price changes are logged by trigger and stored margins
    use sale-line cost snapshots; receipts print stored totals and discounts
    as adjustments, never recomputed from today's catalogue.
  - `[Observed: audit]` Stock is per outlet and transfers write both sides in
    one transaction; search results now state the chosen outlet and its stock
    wording.
  - `[Observed: audit]` Multi-line delivery note/compliant GST invoice and
    customer/party records are not present; receipts are cash slips.
  - `[Assumption]` Staff confuse `cancelled` vs `return`; validate wording in
    T7.

### Persona E — Two-outlet supermarket owner

- **Size:** ~8,000 SKUs; two outlets; owner not at the counter every day;
  employees ring most bills; roles and percentages vary by outlet.
- **Device / language:** owner uses desktop web + phone; staff use Android
  phones; English/Hindi; mixed literacy.
- **Goals:** trust both shops' sales and stock, see which outlet has a problem,
  approve employee catalogue changes, restock before empty, stop shrinkage.
- **Context:** owner is remote; staff choose outlet at the moment of sale;
  approvals wait; 8,000 SKUs make client-loaded search and long lists slow;
  network can drop inside a large shop.
- **Scenario:** Owner opens Home, checks Today sales and stock, sees low stock
  at Station Road, approves a staff price request, then searches on phone to
  spot-check `dettol 500` price and stock at both stores.
- **Friction evidence:**
  - `[Observed: audit]` Search loads the full catalogue client-side and
    previously rendered every match; core search now tokenises and the UI
    caps drawn rows at 50, but 8,000-row catalogue filtering still needs
    indexing/virtualisation for scale.
  - `[Observed: audit]` Chosen outlet context was hidden while searching;
    result stock wording and `Selling from <outlet>` now make it visible.
  - `[Observed: audit]` Approvals, roles, outlet transfer and audit events
    exist; employees' product changes apply only after owner approval.
  - `[Observed: audit]` Dashboard shows Today/Week/Month sales, current stock
    value, revenue chart and sales activity; only four modules by design.
  - `[Observed: audit]` No offline queue; a dropped network blocks reads and
    saved bills.
  - `[Assumption]` Owners want a quick outlet switcher directly inside search
    results, not just the Cart page; validate in T5.

## 3. Key findings ranked

Status reflects the current worktree (this track) vs open work.

### P0 — blocks the core sale/trust job

1. **Search must match real shop language, not exact names.** Multi-word,
   order-independent, punctuation/case-insensitive matching with exact barcode
   priority. *Status: implemented in core `catalogue.dart` and consumed by
   ProductSearch; Inventory uses the same rule. Alias/SKU matching remains
   open.*
2. **Search results must show price, unit and outlet stock before opening.**
   Sellers decide whether to sell from the result row; hiding price/stock adds
   taps and errors. *Status: implemented (₹ price, `per <unit>`, In stock /
   Low stock / None at outlet; `Selling from <outlet>`; cap 50 results).*
3. **No-result and empty states must offer a way forward.** *Status:
   implemented `Clear search` and `Add product` with return path; live region
   text retained.*
4. **Pricing setup is too technical for low-literacy owners.** Margin vs
   Discount with MRP, GST, margin %, selling/purchasing discount % creates
   setup fear and wrong prices. *Status: open — highest-impact Next item;
   needs guided presets and usability evidence.*
5. **Money direction and stock state must be unambiguous words.** Paid /
   cancelled / owes / none / low stock carry meaning without colour or
   symbols. *Status: sale-path stock wording improved; terminology and money
   clarity across bills/Udhar remain open.*
6. **Interruptions must not lose the sale.** Basket persists on device per
   business/account; typed form drafts confirm before discard. *Status:
   partially shipped; offline sale queue and background sync remain open.*

### P1 — high-friction for older / low-literacy / multi-outlet users

7. **Terminology is system-centric.** `Dashboard`, `Inventory`, `Cart`,
   `Record sale`, `Reports` vs `Home/Today`, `Stock`, `New bill/Save bill`,
   `Money & sales/Hisab`. *Status: open; terminology table defined in
   `PRODUCT_THINKING.md`; migrate after comprehension test.*
8. **Localisation and Unicode search.** ASCII-only tokenisation and English
   copy exclude Hindi/regional-first owners. *Status: open.*
9. **Offline resilience.** Supabase network dependency with no local read
   cache/queued bill. *Status: open.*
10. **Named-label navigation at large text.** Large-text phone nav becomes
    icon-only; older users need stable named destinations. *Status: open.*
11. **Scale to 8,000 SKUs.** Client-side catalogue filtering and building up
    to 50 rich rows still needs virtualisation/indexed queries. *Status:
    partially mitigated; open.*
12. **Delivery/invoice depth.** Multi-line delivery note, GST invoice and
    cash/UPI tendered-change clarity are missing. *Status: open.*

### P2 — valuable later, evidence-gated

13. **Udhar (credit ledger)** with plain `Owes you` / `You owe`, respectful
    reminders, no loan ads. *Status: baseline shipped in this track (Finance
    udhaar, khatas, customer payments, credit deposits); reminders remain open.*
14. **Supplier purchases, reorder levels (item/series/shop), variants/size
    matrix, stocktake mode, exports.** *Status: supplier purchases and
    payables baseline shipped; reorder levels, variants, stocktake and exports
    remain later.*
15. **Counter/tablet mode and human-help onboarding** (WhatsApp/phone setup).
    *Status: later.*

## 4. Counter usability test plan (7–8 tasks)

### Setup

- **Participants:** 6 (minimum 5): 2 kirana, 2 hardware/stationery, 1 garments,
  1 two-outlet supermarket owner/staff. Mix literacy; at least 2 Hindi-first
  (with moderator fluent in their language).
- **Device/state:** each participant's own Android phone if possible (one
  desktop-web session for the supermarket owner). Test build from the branch
  under review; sample business with 150–300 realistic SKUs including
  `PVC Pipe – 1 inch – 6 m`, `PVC Pipe – 2 inch – 6 m`, `Dettol Antiseptic
  500 ml`, `Dettol Antiseptic 250 ml`, loose stationery, garments sizes, a
  barcode, low-stock items, an out-of-stock item at Main Road but in stock at
  Station Road, and ~60 `test`/similar items to probe result cap.
- **Room:** quiet corner of the shop or office; observer sits beside/behind
  without pointing. Consent for audio/screen recording; anonymised IDs.
- **Materials:** printed task cards in participant's language (moderator
  reads aloud if needed), device with reset state, timer, note sheet, water.
- **Duration:** 35–45 min; incentive as agreed; stop if distressed.
- **Rules:** think aloud; moderator only clarifies task wording, never how to
  use the app; record help needed; do not fix during the session unless a
  safety/data-loss blocker; reset cart/catalogue between tasks using a
  prepared state snapshot; 200 % text probe set by moderator at the end.

### Moderator script

> "We are testing how easy the app is to use, not testing you. There are no
> wrong answers and you can stop any time. Please think out loud as you do
> each task — tell me what you are looking for, what you expect, and if you
> are unsure. I will not help while you try; if you are stuck, tell me and we
> will move on. Do you have any questions before we start?"

### Tasks and success criteria

Targets are initial guides; update after round 1. "Unaided" = no moderator
hint, no accidental help from bystanders.

| # | Task (read as spoken) | Success criteria | Target | Measures / probes |
|---|---|---|---|---|
| T1 | "A customer wants Dettol 500 ml. Add one bottle to the bill and tell me its price and how many are left at this shop." | Finds `Dettol Antiseptic 500 ml` (not 250 ml) with multi-word query; states ₹ price, unit and stock at outlet from result row without opening; adds 1 | ≤20 s, unaided, correct product | Search phrasing, whether they open product to see price/stock, misread words, confidence 1–5 |
| T2 | "The next customer wants a 1-inch PVC pipe, 6 metres long. Add 2 and tell me if stock is low. Then find the product with this barcode [card/real label]." | Finds correct spec in any word order/punctuation; adds 2; reads low/available stock; barcode finds exact product first | ≤25 s, unaided, no wrong variant | Order/punctuation typed, variant confusion, barcode scanning/typing, price-per-metre reading |
| T3 | "You start a bill with two items, then the phone rings / another customer interrupts. Come back and finish: what is still in the bill?" | Items remain in bill after navigating away/backgrounding; participant can resume and state count; no silent loss | Interruption handled; basket intact; resumes ≤15 s | Whether they expect draft to persist, panic/backtracking, clear wording of draft state |
| T4 | "A customer asks for an item that is not in your catalogue. From search, add it to the catalogue and put it on a bill." | Reaches `Add product` from no-result state (or explains path); completes product fields with visible labels; returns to selling flow | Completes with ≤1 assistance; no dead end | Whether they find `Add product`, field label comprehension, pricing confusion, return path awareness |
| T5 | "You are selling from Main Road. Find the item that has none here but is in stock at Station Road. What does the screen tell you, and what do you do?" | Notices chosen outlet (`Selling from Main Road` / `None at Main Road`); understands why Add is disabled; can explain where stock is/next step | Correct explanation unaided | Outlet awareness, whether they look for outlet switcher, trust/confusion about disabled Add |
| T6 | "Create a new product for a 1 kg sugar packet priced at ₹45 and cost ₹40. Explain how you set the price." | Enters name, unit, price/cost or MRP path; understands what the final selling price is; no hidden GST/margin surprise | Completes unaided or reveals concrete pricing-simplification findings | Which pricing method chosen, time spent, questions about MRP/GST/margin/discount, error recovery |
| T7 | "Show me how much you sold today, find the last bill, and tell me if it is paid or cancelled. Then cancel this wrong sale if you are allowed." | Reads Today total with ₹; finds past bill; states Paid/Cancelled in words; cancellation asks confirmation naming action; understands stock returns | Correct money reading; destructive action confirmed; 0 accidental cancels | Money direction, technical words, search for history, fear of cancel, confirms cancel vs scrim |
| T8 | "Before closing, check what you need to buy and copy the list to send to your supplier on WhatsApp." | Opens What to buy/Restock via Reports; edits quantity; copies list; pastes text | Completes unaided ≤60 s | Discoverability from Reports, wording "reorder", copy feedback, low-stock comprehension |
| Probe | Moderator sets text size to 200 % and asks: "Find the lamp (or Dettol) again and read me its price and stock." | No clipped text, no overflow, price/unit/stock readable, Add reachable ≥48 px; name wraps | Readable and usable with 1.5–2× text | Clipping, horizontal scroll, hidden actions, zoom/text-size comfort |

**Overall success threshold for round 1:** ≥5 of 6 participants complete
T1–T5 and T8 unaided and correctly; zero money-direction misreads; zero
accidental destructive actions; no P0 accessibility blocker at 200 % text.
T6 is diagnostic for pricing simplification: record comprehension and effort
even if success is low; do not blame participants.

### Metrics captured per task

- Completion: success / success with help / fail / wrong result.
- Time on task (seconds) and number of taps/backtracks.
- Errors: wrong product, wrong variant, wrong outlet, wrong quantity, wrong
  money reading.
- Assistance: none / verbal hint / moderator action.
- Post-task ease rating 1–5 (1 = very hard, 5 = very easy) and confidence
  before saving (1–5).
- Verbatim quotes and observed hesitation points (>3 s).
- Optional short debrief SUS-style 5 questions if time allows; not a
  substitute for task observation.

### Observation checklist

While watching, mark each occurrence with timestamp/task:

- [ ] Eyes/thumb go to search, price, stock, outlet header or action first.
- [ ] Reads numbers/words aloud; asks "what does this mean?".
- [ ] Hesitates >3 s or repeats same tap/query.
- [ ] Opens product page unnecessarily to find price/stock.
- [ ] Uses unexpected words/order/punctuation or non-English words in search.
- [ ] Fails to notice `Selling from` / outlet name or disabled Add reason.
- [ ] Looks for a misplaced control, back button, or hidden navigation label.
- [ ] Loses draft/expects loss; reacts to confirmation or toast.
- [ ] Misreads money direction, discount, payable/paid, or cancel effect.
- [ ] Recovers from an error without help; or abandons.
- [ ] Emotional tone: confident, neutral, frustrated, embarrassed, rushed.
- [ ] Text at 200 % clips, overlaps, ellipsizes or hides an action.
- [ ] Requests a language, voice input, calculator, paper or human help.

### Debrief (5–10 minutes)

1. "Which task felt easiest? Which one made you stop and think? What did you
   expect to happen?"
2. "Tell me in your own words what this screen is for" (show Home / search row
   / a bill line / restock).
3. "When you saw `₹1,500 per pc` and `Low stock: 3 pc at Main Road`, what did
   that mean to you?" (and `None at Main Road`; `Selling from`).
4. "What word would you use in your shop for Dashboard / Inventory / Cart /
   Reports?" (capture exact terms/language).
5. "How did you decide the selling price in T6? What was confusing about
   MRP, GST, margin or discount?"
6. "What did you think would happen to the bill when you were interrupted?
   What happened?"
7. "If you could remove one thing or change one word on this screen, what
   would it be?"
8. "Would you use this at your counter tomorrow? What would stop you?"
9. Pricing/localisation/offline probes only if not covered: "What happens on
   your phone when the internet is slow?", "Which language do you prefer?"
10. Thank them; explain how notes will be anonymised and used.

### After each session

- Write a 1-page note within 24 hours: context, task table, top 3
  observations with timestamps, verbatims, severity (P0 blocker / P1
  friction / P2 polish), confidence.
- Update key findings and the Now/Next/Later roadmap in
  `docs/PRODUCT_THINKING.md`; do not add a feature to Next without an
  observed task failure or a repeated request across shops.
- Share anonymised findings with the owner before merging any behaviour change
  that affects money, stock or destructive actions.

## 5. Competitor lessons and GStock differentiation

Public product positioning and common shopkeeper patterns; validate specifics
locally rather than copying marketing claims.

| Product | What it is known for (lesson) | Caution for GStock | GStock stance |
|---|---|---|---|
| **Vyapar** | Broad billing, GST, inventory and reporting suite for small businesses | Feature breadth can overwhelm low-literacy counter use and slow onboarding | One core job — save the bill before the customer walks; four-module Home; features enter through the four boxes, not a mega-menu |
| **myBillBook** | Billing + inventory + payments/udhar with reports | Configuration depth (tax, items, reminders) competes with counter speed; upsells can distract | Simple stock ledger and per-outlet truth; keep setup guided and pilot-tested; no upsell clutter in the sale path |
| **Khatabook** | Simple digital khata/credit ledger adopted at scale through plain language and local trust | Monetisation via lending/ads erodes trust; credit products can create pressure | No ads, no loans, no credit scoring; if Udhar ships, it is a plain Box 2 ledger with explicit `Owes you` / `You owe` and respectful reminders |
| **OkCredit** | Shopkeeper credit ledger with customer reminders | Reminder tone can feel like collection pressure; balances must be unambiguous | Explicit money direction and human wording; no shaming or automated harassment; no loan funnel |
| **Dukaan AI** | Online storefront/D2C plus AI assistance | Online-selling workflows are not the daily counter job; super-app/storefront bloat distracts from billing | Counter-first; no storefront/super-app sprawl; AI only if it removes a measured counter step without hiding mistakes |
| **QueueBuster** | POS/queue/order management with human sales-led onboarding | Setup can be heavy and support-dependent; offline and local language are critical | Human help is respected as a recovery path, but the product must be usable unaided; offline and local language are explicit roadmap gaps to close |

### What GStock deliberately does differently

- **No ads, no loans, no paid ranking, no data selling.** The owner's data is
  not a monetisation surface.
- **No super-app bloat.** No recharges, cabs, storefronts, feeds or games in
  the till.
- **Offline and human help expectations:** show pending vs saved honestly;
  offer retry and a human/WhatsApp support path; never pretend a failed save
  succeeded. (Offline queue itself is still an open roadmap item.)
- **Counter mode clarity:** chosen outlet visible while selling, big 48 px
  targets, 200 % text, words not colour-only, no childish gamification.
- **Trust by construction:** append-only stock ledger, sale-line cost
  snapshots, stored receipt totals, trigger-logged price history, owner
  approvals and audit events, integer paise.
- **Plain shop language:** `Home/Today`, `Stock`, `New bill`, `Save bill`,
  `Money & sales`/`Hisab`, `What to buy`, `Stock history`, `Past bills`,
  `Owes you` / `You owe` — tested with real owners before rollout.
- **Low-literacy accessibility as a feature:** multi-word search, facts in
  result rows, explicit stock wording and recovery actions (`Clear search`,
  `Add product`), respectful errors, drafts preserved.

## 6. High-impact product changes not yet implemented

Track these explicitly so this research guide does not imply they shipped:

1. **Pricing simplification** — guided presets/simple price & cost ahead of
   Margin/Discount + MRP/GST setup (P0, Next).
2. **Localisation + Unicode search** — Hindi/regional copy, translated
   validation/errors, non-ASCII token search (P1, Next).
3. **Offline-first sales** — local catalogue cache, queued bills with clear
   pending/synced state, retry and no data loss (P1, Next).
4. **Multi-line delivery note / GST invoice** and cash/UPI tendered-change
   fields; current receipt PDF is a cash slip (P1, Next).
5. **Named-label navigation at large text** — stop dropping tab labels for
   older/large-text users (P1, Next).
6. **Scale for 8,000 SKUs** — server-side/indexed search or virtualised list,
   product aliases/SKU matching, outlet quick-switch in search (P1, Next).
7. **Terminology migration** — roll out the shop-word table across screens
   with tests after usability validation (P1).
8. **Udhar / credit ledger** — baseline shipped in this track (Finance
   udhaar, customer khatas, deposits, bill payments); respectful reminders and
   deeper credit reporting remain open.
9. **Supplier purchases, reorder levels, variants/size matrix, stocktake,
   exports/backups, counter/tablet mode** — supplier purchases/payables
   baseline shipped; the rest remains later.
