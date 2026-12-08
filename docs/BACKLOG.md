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
| Sales counter | scan or typed line, stock refusal, print | basket, catalogue price, record sale, receipt | - |
| Stock in / out | add-stock sheet | record and transfer forms, opening stock | purchase flow with supplier |
| Bill history | list by day, open lines, delete restores stock | history, detail, receipt; void next | I3b |
| Movements ledger | full screen, direction/staff/place/period filters | per product only | I1 |
| Price history | ledger + bulk price update | ledger + percentage change with preview, both logged by trigger | fixed-price move |
| Import | xlsx parse → plan → review → apply | CSV parse → review → one-transaction apply | xlsx |
| Labels | CODE128 A4 sheets | pick by outlet and category, A4 PDF | - |
| Restock | planner with order quantities | read-only low list | I2 |
| Reports | value at cost/price, category split, 7-day moves | outlet comparison, top items, stock value and category split, dead stock, movement summary | - |
| Export / print | PDF and xlsx on device | A5 receipt, A4 label sheet | xlsx |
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

### I3 — Sale detail and receipt · `feat/sale-detail` · built, in review

A recorded sale becomes a document.

- Detail page: lines, outlet, when, total, payment; the owner also sees cost and
  margin, an employee does not.
- A5 PDF with the embedded Geist face, printed or saved through the platform
  dialog. The document is built from the stored sale, never repriced.
- History: today / 7 days / this month, newest first, opened from Sales. The
  database's policy decides whether a person sees every sale or only their own.
- A discount at the till shows as an adjustment, so the receipt total and the
  line prices never silently disagree.
- Void is deferred to I3b: it needs a new SQL function that writes compensating
  movements and excludes the sale from every report, which is a schema change
  and should be reviewed on its own.

Landing: `Bill`, `BillLine`, `BillSummary`, `shortSaleId` in core with 7 tests;
`billHistory` / `bill` reads in the repository; `billPeriodProvider`,
`billHistoryProvider`, `billProvider`; `BillsScreen`, `BillScreen`,
`BillHistoryRow`; `buildReceiptPdf` / `shareReceipt` with the font declared as
an app_shared asset; the recent-sales strip now opens the same detail page and
links to the full history.

### I3b — Void a sale · `feat/void-sale`

The one thing I3 left out, because it changes the schema.

- Owner only, with a reason, inside the sale detail page.
- `sales.voided_at` / `voided_by`, and a `void_sale` function that writes a
  compensating movement per line. Nothing is deleted.
- Every report and dashboard total excludes voided sales; a void is not a sale
  of zero, it is a sale that did not happen.

### I4 — Bulk import · `feat/stock-import` · built, in review

Onboarding a shop with 500 items, without a spreadsheet of mistakes.

- CSV parse → plan → review → apply, pasted or opened from disk.
- Match on barcode first, then name ignoring case and extra spaces. A row that
  changes nothing is shown but never written.
- One database call applies the file in one transaction, so a bad row rolls the
  whole import back instead of leaving half a catalogue behind.
- Opening stock is written only for a product this same file creates, so
  replaying the file updates products and cannot double the shelf. An existing
  product with a quantity is refused with "record a purchase instead".
- A duplicate inside the file, an unknown outlet, a negative amount or a value
  that is not a number is reported with its line number and disables apply.

Landing: `parseCsv`, `planImport`, `ImportPlan`, `ImportLine`, `ImportOutcome`
in core with 13 tests; `import_catalogue` in
`20261208120000_catalogue_import.sql` (owner-only, 2000-row cap, one
transaction); `importCatalogue` on the repository; `ImportScreen`, reached from
Inventory for an owner, with `file_selector` for opening a `.csv`. xlsx is
deferred: the file format is the easy half, mapping arbitrary supplier columns
is the hard half, and it needs a real supplier file to design against.

### I5 — Barcode labels · `feat/barcode-labels` · built, in review

- Pick by outlet and category. Only active products that have moved at that
  outlet, and carry a barcode Code 128 can draw, reach the sheet; a sold-out
  product still qualifies, a catalogue entry that was never received does not.
- The bars are drawn on the device, an A4 page holds 3 columns × 8 rows, and
  the PDF is shared or saved as one file.
- Every product left out is counted by reason: not stocked, no barcode,
  inactive, so a short sheet is explained rather than mysterious.
- A label prints the name, the price, the bars and the human-readable code.

Landing: `planLabels`, `LabelPlan`, `canPrintBarcode` in core with 6 tests;
`stockedProductIds` read (the `product_stock.last_movement_at` column is the
evidence, no new schema) and `stockedProductIdsProvider` keyed by outlet;
`buildLabelPdf` / `shareLabels`; `LabelSheetPreview`, a `CustomPainter` that
draws the same geometry and the same Code 128 encoder as the PDF;
`LabelsScreen`, reached from Inventory. The Geist loader moved to
`pdf/geist_font.dart`, now shared by receipts and labels.

Deferred: more than one copy of a label, a printer-specific label size, and
exporting the label list as a spreadsheet.

### I6 — Reports depth · `feat/reports-depth` · built, in review

- What the shelves are worth: the same units at cost and at list price, with
  the margin still locked in the goods, then the split by category. A product
  with no category is grouped under "Uncategorised" instead of disappearing.
- Dead stock: stock that has not sold in 30, 60 or 90 days, biggest pile of
  money first, with the quantity, the cost tied up and when it last sold. A
  product that has never sold is aged from the day it entered the catalogue,
  so one received last week is not called dead.
- Movement summary for the selected report period: per outlet, what came in,
  what left, what sold and what was written off. Sales are counted apart from
  the other outflows, and damage stays the only red number.

Landing: `valueStock`, `valueByCategory`, `deadStock`, `stockByProduct` and
`DeadStockItem` in core with 9 tests; `OutletMovement` in core and
`lastSold` / `movementSummary` reads; migration `20261208130000_reports_depth`
adds `product_last_sale` and `movement_summary` (membership-checked, security
definer, no new tables); `lastSoldProvider`, `movementSummaryProvider`,
`deadStockWindowProvider`, `deadStockProvider`, `stockValueProvider`,
`categoryValueProvider`; three new panels on Reports, the category and outlet
rows stacking at 200 % text.

Deferred: a free date range for dead stock, aging by batch, and a stock-move
chart. The 7-day sales line already lives on the dashboard.

### I7 — Price history and bulk update · `feat/price-ledger` · built, in review

- A price history: every real move of a list price or a cost price, newest
  first, grouped by day, with the old and new figure and the person who made
  it. A save that only edits a name records nothing.
- A bulk change by percentage, scoped to one category or the whole catalogue,
  rounded to ₹1, ₹5 or ₹10. The page shows the old and new figure for the first
  few products and how many stay put; the button says how many will move.
- The update is one SQL transaction, owner-only, and the same arithmetic runs
  on the device and in the database, so the approved preview is what is
  written.
- An employee reads the history but has no bulk panel: a price change is an
  owner's decision, exactly as a stock adjustment is.

Landing: `roundToStep`, `planPriceChange`, `PricePlan`, `PriceChange`,
`groupPriceChangesByDay` in core with 9 tests; migration
`20261208140000_price_ledger` adds `price_changes` and a trigger that logs any
path which moves a price, plus `bulk_update_prices` (owner check, bounds, one
update); `priceChanges` and `bulkUpdatePrices` reads; `pricePeriodProvider` and
`priceChangesProvider`; `PricesScreen` reached from Inventory; six widget tests.

Deferred: fixed-price moves, scheduled changes, and a per-product price chart.
The product's own form already records single changes, and the history shows
them.

Later, if wanted: suppliers, purchase orders, stocktakes.

## How we work

- One branch per increment (`feat/…`), commits as the owner's address.
- Pure logic in `packages/core` gets a failing test first; UI gets a widget test
  for its states.
- Each increment keeps the palette and accessibility tests green, and is
  checked at 390 px and 1440 px in the preview.
- Merge to `main` only on the owner's confirmation.
