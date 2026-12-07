# Feature backlog

The reference for this list is the Stockeo reverse-engineering report
(`D:\breakdown\Stockeo_App_Reverse_Engineering_Report.txt`, 2026-11-28). It is
used for its **feature list and domain behaviour only**. No code, naming,
Firestore design or UI is taken from it, and none of its defects are inherited.

## What stays ours

- Supabase with row-level security, an append-only `stock_movements` ledger, and
  integer paise. Stock is never written as an absolute number.
- Business / outlet / membership tenancy with roles and an approval queue for
  employee changes.
- Prices belong to the business; stock is counted per outlet.
- The warm-paper editorial UI in `app_theme.dart`, the 60-30-10 palette and the
  palette/accessibility tests.

Deliberately **not** copied from the reference: the accessibility-service key
filter, absolute stock writes, free-text staff attribution, device-clock
timestamps, whole-collection downloads, open tenancy, and PDFs with unembedded
fonts.

## Where we are

| Area | Reference has | GStock today | Next |
|---|---|---|---|
| Auth, joining | email + password, no verification | password, invite keys, owner approval, leave flow | — |
| Catalogue | items table, two hard-coded places | products + per-outlet stock, search, proposal/approval | category filter |
| Sales counter | scan or typed line, stock refusal, print | basket, catalogue price, record sale, recent totals | bill detail + receipt |
| Stock in / out | add-stock sheet | record and transfer forms, opening stock | purchase flow with supplier |
| Bill history | list by day, open lines, delete restores stock | last 25 totals only | I3 |
| Movements ledger | full screen, direction/staff/place/period filters | per product only | I1 |
| Price history | ledger + bulk price update | none | I7 |
| Import | xlsx parse → plan → review → apply | none | I4 |
| Labels | CODE128 A4 sheets | none | I5 |
| Restock | planner with order quantities | read-only low list | I2 |
| Reports | value at cost/price, category split, 7-day moves | outlet comparison, top items | I6 |
| Export / print | PDF and xlsx on device | none | I3, I5 |
| Team, account | staff names as free text | roles, keys, approvals | business settings |

## Increments

Each increment ships on its own branch, behind tests, and is reviewable in the
preview before it merges. Nothing merges to `main` without the owner.

### I1 — Stock ledger · `feat/stock-ledger` · built, in review

The whole business's stock changes in one place, not just one product's.

- Period: today / 7 days / this month, with its own notifier so the ledger does
  not move the reports page under the reader.
- Filters: in, out, both; outlet.
- Grouped by day, newest first: time, product, outlet, signed quantity, kind,
  and who did it (the database already hides a colleague's profile from a
  non-owner, so an employee sees "—" rather than a name).
- Entry points: a card on Reports, and an action on Inventory.
- No schema change; reads `stock_movements` with embedded product and outlet.
- Shared components: `PeriodChips` (extracted from Reports), `FilterChips`,
  `MovementRow`, `DayGroup`.

Done when: both roles can read it, the empty / loading / error states are real,
200 % text does not clip, and the four suites pass.

Landing: `stockLedgerProvider` + `tenancyRepository.stockLedger` (one embedded
query, capped at 300 rows), `groupLedgerByDay` in core with its own tests,
`ChoiceChips` shared with Reports, `LedgerDayGroup` + `LedgerRow`, and the page
reachable from both Reports and Inventory. The reports period was left alone;
the ledger has its own notifier.

### I2 — Restock planner · `feat/restock-planner` · built, in review

Turn the low-stock read into a purchase list.

- Every product at or below its reorder point, worst first, across outlets.
- Editable order quantity, suggested as the shortfall to the line (minimum 1).
- Summary: items, units, estimated cost from `cost_paise`.
- Copy the list as text; remember the working list per business.

Landing: `suggestedOrderQty` / `planRestock` / `RestockPlan` in core with 13
tests, `restockPlanProvider` derived from products + stock, `RestockDraftStore`
(SharedPreferences, per business, not on the server), `RestockScreen` reached
from the dashboard queue, and the summary reuses `MetricLedger`.

### I3 — Sale detail and receipt · `feat/sale-receipt`

A recorded sale becomes a document.

- Detail page: lines, outlet, staff, when, total.
- A4/A5 receipt as PDF with an embedded font, share or print.
- Void writes compensating movements; nothing is deleted.

### I4 — Bulk import · `feat/stock-import`

Onboarding a shop with 500 items, without a spreadsheet of mistakes.

- CSV first, xlsx after: parse → plan → review → apply.
- Match on barcode, then exact name. Nothing is written until the owner
  confirms; every applied change is a movement, never an absolute count.

### I5 — Barcode labels · `feat/barcode-labels`

- Pick by outlet and category, skip products that have never had stock.
- CODE128 drawn locally, A4 sheet preview, PDF export.

### I6 — Reports depth · `feat/reports-depth`

- Value at cost and at selling price, value by category, dead stock (no sale in
  N days), and the movement summary per outlet.

### I7 — Price history and bulk update · `feat/price-ledger`

- A ledger of price and cost changes with old and new values.
- Bulk update by percentage or fixed price, applied as a transaction, logged.

Later, if wanted: suppliers, purchase orders, stocktakes, scheduled price
changes.

## How we work

- One branch per increment (`feat/…`), commits as the owner's address.
- Pure logic in `packages/core` gets a failing test first; UI gets a widget test
  for its states.
- Each increment keeps the palette and accessibility tests green, and is
  checked at 390 px and 1440 px in the preview.
- Merge to `main` only on the owner's confirmation.
