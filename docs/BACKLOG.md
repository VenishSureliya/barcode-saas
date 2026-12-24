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
- Every feature belongs to one of the four priority boxes in
  [`docs/WORKFLOW.md`](WORKFLOW.md): sell now, run the shop, quick interruptions,
  or later.

Deliberately **not** copied from the reference: the accessibility-service key
filter, absolute stock writes, free-text staff attribution, device-clock
timestamps, whole-collection downloads, open tenancy, and PDFs with unembedded
fonts.

## Where we are

Shipped in `0.5.1+29` (web demo and the published APK), including the page
polish and patch-first update delivered as a Tier 1 Android patch: I1 to I7 below. The
right-hand column is the measured gap, not a wish list - it was taken by
reading our own screens and SQL, not from the report.

| Area | Reference has | GStock today | Gap |
|---|---|---|---|
| Auth, joining | email + password, forgot-password link, no verification | password, invite keys, owner approval, leave flow | no self-service password reset in the app |
| Catalogue | table with per-place counts, sortable, remembered filters | search, per-outlet stock, approval queue | no sorting, filters live and die with the widget |
| Product form | unit decides whole vs fractional, margin shown, per-place counts, own low line | name, barcode (camera), category, unit, price, cost, reorder point, opening count per shop | no per-outlet counts on edit, no margin in the form |
| Sales counter | scan to add, typed-in line, stock refusal, per-line place | basket, typed quantity, per-sale outlet, receipt | no scan-to-add, no ad-hoc line, no stock guard (UI warns, SQL does not) |
| Bill history | list by day, delete restores stock | history, detail, receipt, A5 PDF | void (I3b); deletion stays impossible on purpose |
| Movements ledger | direction/staff/place/period, grouped by day | the same, with actor | — |
| Price history | ledger + bulk price update (percent or fixed) | ledger + percentage change with preview, both logged by trigger | absolute set, cost editing |
| Import | xlsx parse → plan → review → apply | CSV parse → review → one-transaction apply | xlsx, when a real supplier file exists |
| Labels | CODE128 A4 sheets, no label for never-stocked goods | pick by outlet and category, A4 3×8 PDF, exclusions counted | — |
| Restock | three-level low line (item → series → default), printable plan | shortfall to the item's reorder point, editable quantity, clipboard text | series and default lines, printable plan |
| Reports | value at cost/price, category split, top by value, lowest stock | outlet comparison, top items by quantity, value at cost and list, category split, dead stock, movement summary | top by value, lowest-stock list |
| Export / print | item list and stock report as PDF/xlsx | A5 receipt, A4 label sheet | catalogue and stock-report export |
| Team, account | free-text staff names, shop rename, low-line settings | roles, keys, approvals, outlets | business settings surface (rename, default low line) |

## Increments

Each increment ships on its own branch, behind tests, and is reviewable in the
preview before it merges. Nothing merges to `main` without the owner.

### I0 — One address per page · `feat/web-routing`

The app frame is constant and every page has a URL, the way YouTube keeps its
chrome and changes the address on the history tab.

- One router, mounted **inside** the shell, so the rail (desktop) and the tabs
  (phone) are structurally outside it and no page can cover them.
- Every page is an address: `/inventory`, `/inventory/new`,
  `/inventory/product/<id>`, `/inventory/product/<id>/edit`,
  `/sales/history`, `/sales/bill/<id>`, `/restock`, `/reports`, `/team`,
  `/outlets`. `AppPath` is the one list, so a link and a tab cannot disagree.
- The selected tab is read from the address, not from state: a refresh, a
  shared link and Back all leave the rail honest. A detail page keeps its tab
  lit (a product is Inventory, a bill is Sales).
- Web uses the path strategy plus a Cloudflare `_redirects` fallback, so a
  refresh on a deep link loads the app instead of 404-ing.
- Back is navigation, not a stack pop: it returns to the page the address was
  opened from (the till for a bill the cashier just made, the dashboard for a
  product opened from the dashboard), falling back to the address one level up
  when there is no hint — after a refresh or a shared link. The phone's system
  back gesture takes the same route via `PopScope`.
- A link to an unknown page, or to a tab this role cannot open, lands on the
  dashboard instead of an error screen outside the frame.
- No schema change.

Done when: opening a product keeps the rail, the address changes, Back returns
somewhere sensible, and the four suites pass.

Landing: `app_paths.dart` (`AppPath` + `sectionOf` + `parentOf`/`backTarget`),
`app_router.dart` (`buildAppRouter` + `ShellRoute` + tab fade and page
transitions), `AppShell` as `Router.withConfig` around a constant `AppChrome`,
`routedApp` in `testing.dart` for tests that navigate, `routing_test.dart`, and
`web/_redirects`.

### I1 — Stock ledger · `feat/stock-ledger` · shipped in `0.2.0+16`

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

### I2 — Restock planner · `feat/restock-planner` · shipped in `0.2.0+16`

Turn the low-stock read into a purchase list.

- Every product at or below its reorder point, worst first, across outlets.
- Editable order quantity, suggested as the shortfall to the line (minimum 1).
- Summary: items, units, estimated cost from `cost_paise`.
- Copy the list as text; remember the working list per business.

Landing: `suggestedOrderQty` / `planRestock` / `RestockPlan` in core with 13
tests, `restockPlanProvider` derived from products + stock, `RestockDraftStore`
(SharedPreferences, per business, not on the server), `RestockScreen` reached
from the dashboard queue, and the summary reuses `MetricLedger`.

### I3 — Sale detail and receipt · `feat/sale-detail` · shipped in `0.2.0+16`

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

### I4 — Bulk import · `feat/stock-import` · shipped in `0.2.0+16`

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

### I5 — Barcode labels · `feat/barcode-labels` · shipped in `0.2.0+16`

- Pick by outlet and category. Only active products that have moved at that
  outlet, and carry a barcode Code 128 can draw, reach the sheet; a sold-out
  product still qualifies, a catalogue entry that was never received does not.
- The bars are drawn on the device, an A4 page holds 3 columns × 8 rows, and
  the PDF is shared or saved as one file.
- Every product left out is counted by reason: not stocked, no barcode,
  inactive, so a short sheet is explained rather than mysterious.
- A label prints the name, the bars and the human-readable code. The price was
  dropped on the owner's call: a sticker that has to be reprinted whenever a
  price moves is not a sticker, and the till knows the price anyway.

Landing: `planLabels`, `LabelPlan`, `canPrintBarcode` in core with 6 tests;
`stockedProductIds` read (the `product_stock.last_movement_at` column is the
evidence, no new schema) and `stockedProductIdsProvider` keyed by outlet;
`buildLabelPdf` / `shareLabels`; `LabelSheetPreview`, a `CustomPainter` that
draws the same geometry and the same Code 128 encoder as the PDF;
`LabelsScreen`, reached from Inventory. The Geist loader moved to
`pdf/geist_font.dart`, now shared by receipts and labels.

Deferred: more than one copy of a label, a printer-specific label size, and
exporting the label list as a spreadsheet.

### I6 — Reports depth · `feat/reports-depth` · shipped in `0.2.0+16`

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

### I7 — Price history and bulk update · `feat/price-ledger` · shipped in `0.2.0+16`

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

### I8 — A till that cannot oversell · `feat/sale-stock-guard`

The reference shipped this wrong (F-02: it decrements without checking, so an
outlet can go negative) and so did we: `record_sale` inserts `-qty` without
looking at what the outlet holds. This is the one gap that is a correctness
defect rather than a missing feature.

- `record_sale` refuses a line whose quantity exceeds the outlet's stock, and
  says which product and how many are actually there.
- The cart already shows "None at this outlet" in danger red; the row becomes
  unaddable, and the RPC's message is surfaced rather than swallowed.
- Available quantity shown per line so the counter can see the limit before
  hitting Record.
- No schema change beyond a `raise exception` in the function.

Done when: a sale that would go negative is refused with a readable message,
the same sale still succeeds at a second outlet that has stock, and the
existing sale tests still pass.

Landing: `20261216120000_a_sale_cannot_oversell.sql` replaces `record_sale`
with a per-line check against the outlet's summed movements (so a product
listed twice is counted twice) and a message in the shop's words — "Solstice
Desk Lamp has 3 pc at Main Road, so this sale cannot take 5." The picker row is
disabled when the outlet holds none, each basket line carries `· 3 at this
outlet`, a line over the shelf turns that note red and says `Only 3`, and
Record is withheld until it fits. The till now names the sale's business from
the chosen outlet instead of waiting on the session, so pressing Record can no
longer do nothing. Tested by `sales_test.dart` at the screen, `tenancy.sql` for
the database (refusal, rollback, and the same cart succeeding at a second
outlet).

### I9 — Scan to add · `feat/till-scanner`

The camera scanner exists (`barcode_scan_button`, `barcode_scanner_page`) and
the keyboard-wedge parser exists in core with tests, but neither is reachable
from the till. The reference solved this with a system-wide accessibility key
filter (F-01) — a design we will not repeat.

- A scan button on the till opens the scanner; an exact barcode match adds or
  increments that line.
- `GunScanField` and `KeyboardWedgeParser` are used for USB/Bluetooth guns,
  scoped to the page that wants them, so a scan cannot land in a text field
  somewhere else.
- An unknown barcode says so, and offers the catalogue's add-product flow
  (and, if I10 lands, a typed line).
- No schema change.

Landing: the till has one field for both jobs. `GunScanField` was unused and
carried a label above a box that fought the search box for focus, so it became
`ScanField`: a gun is a keyboard, it types into whatever has focus and ends with
Enter, so the search box *is* the scan box. The burst lands where the counter can
see it, the same characters filter the list, and Enter hands the code to
`scanServiceProvider`, the one pipeline — `KeyboardWedgeParser` completes the
codes from guns configured to send no terminator at all, and a delete or paste
starts the parser's buffer again rather than describing text that is gone.

`BarcodeScanButton` sits beside the field and reports through the same stream, so
the camera and a gun read alike, and the pipeline's duplicate window still turns
a double-fire into one line. A scan is an increment, not a repeat of the tap
(scanning the same item twice makes it two); the outlet's shelf is the ceiling, so
a scan of something with none here is refused and the last one cannot be
exceeded. A code with no product leaves a quiet row in the picker — "…is not in
the catalogue · Add it" — which opens the product form and returns to the till.

Enter on text with a space in it is a search, not an unknown barcode: no real
symbology has a space, so "desk lamp" stays a filter. The field takes focus on
open only in the side-by-side layout, where a physical keyboard is already there;
stacked on a phone it does not, so the soft keyboard never covers the list the
counter is about to tap. No schema change. Six tests in `sales_test.dart` cover
the gun, the increment, the refusal, the typed code, the search that is not a
barcode, and the unknown code's way into the catalogue.

### Review pass — chrome and confirmation · `polish/feedback-and-chrome`

Findings from walking the preview as a shopkeeper. Four changes, all UI:

- **The hover blink.** Every hover and press fade started from `Color(0x00000000)`.
  That is transparent *black*, so `Color.lerp` walked through dark grey frames on
  the way in and out, and a light page showed a flicker. `AppTheme.hidden(color)`
  returns the same hue at zero alpha, so the fade never leaves its own colour;
  every animated transparent now uses it, and `fade_test.dart` fails if a bare
  transparent black comes back.
- **The page name moved to the bar.** The rail says who you are (the business,
  under the wordmark) and the top bar says where you are (Dashboard, Inventory,
  Sales…), from `AppPath.titleOf`. The business is no longer printed twice, and
  the name is still on screen when a page scrolls.
- **The heading block is gone.** `PageScaffold` used to open every page with a
  large title, an eyebrow and two lines of prose — space a shopkeeper reads once
  and then scrolls past forever. The frame now starts with the page's own
  controls; a record's name (a product, a bill) sits inside its card, where it
  belongs. Actions move to the top right of the frame.
- **Every action answers.** A toast carries a tone: blue for a note, a tick for
  a success, the red rule plus the warning icon for a refusal. Successes speak in
  the shopkeeper's terms ("Sale recorded · ₹1,300 at Main Road"); a failure
  nobody wrote a sentence for still says "Something went wrong. Nothing was
  saved. Try again." instead of vanishing. Forms that own an inline error keep
  it, and now get the toast too.

The local preview was the reason the last one looked missing: it has no backend,
so every save threw and nothing was said. `DemoStore` in `testing.dart` is an
in-memory shop behind the same `TenancyRepository`, so a preview save really
lands — the product appears, the sale shows in its history, and the
confirmation is the truth. Five tests in `preview_store_test.dart` hold it to
that, and three in `feedback_test.dart` cover the tones.

### The product form, answered · `feat/product-form`

The owner's nine points, in the order the form asks them:

- **It is a form, not a card.** The `AppSurface` box and the rules between groups
  are gone. The page is one left-aligned column with a hairline's worth of gap
  between groups, which is what "free floating" means: the field is the shape,
  not a box inside a box.
- **Name and category share a line.** `_columns` lays a row out and stacks it
  under 620 px; the name takes three parts of the line and the category two.
  Prices, cost and unit sit on the next line, then the per-shop counts, then the
  reorder point. `PageScaffold.gutter` takes the page's side margin, and the form
  asks for 24 px rather than the default 48: the content starts near the rail and
  runs right, the way a video site does, instead of floating in the middle of a
  wide screen.
- **Words a parent would use.** Labels are `bodyStrong` — not the 10.5 px
  eyebrow — because the people filling this in are often 50 or 60. "Selling
  price" and "purchase cost" say which is which, and every field carries one line
  of plain explanation under it.
- **Category and unit are chosen from the shop's own words.** `categoryChoices`
  and `unitChoices` (core) read the catalogue and lift the distinct categories
  and units out of it, with a short `commonUnits` list for a new shop; the
  catalogue's spelling wins over a differently-cased duplicate. Each menu ends
  with "Add a category" / "Add a custom unit", one dialog, name only — deeper
  unit configuration is the part the owner deferred.
- **Counts step, one line per shop.** `QtyStepper` puts a 48 px minus and plus
  beside the number, clamps at zero, and rebuilds off the controller so two quick
  taps count twice. Opening stock is `StockByOutlet`: a row per outlet, name on
  the left and the stepper beside it, because a delivery can reach the front shop
  and the back room on the same afternoon. Two shops is two rows and no second
  trip to the stock screen; only the rows above zero become movements, and a
  retry after a half-finished save records only the shelves it had not reached.
  An employee's approval carries one location, so the form says so rather than
  quietly dropping the other.
- **A barcode is not optional on create.** Leaving the box empty opens
  `showMissingBarcodePrompt`: generate a code, scan the packet, and a checkbox
  that stops it asking. The preference lives in `ProductPrefs` on
  `SharedPreferences` and tolerates a read/write failure, so a locked-down
  browser still saves. Generated codes are real EAN-13 in the `20` GS1 store
  range with a computed check digit (`barcodes.dart`) and skip codes the
  catalogue already holds. An edit never blocks, so imported products without
  codes stay editable.
- **The menus were finished, not just opened.** `ChoiceField`'s popover is capped
  at 340 px instead of stretching to a 600 px field, rows are 48 px with 2 px of
  padding, the text starts at the left (shadcn centres a popover by default), and
  a hovered row steps to the hairline tone — `muted` on a 340 px panel was not a
  hover anyone could see. `AppPressable` now tracks the pointer with its own
  `MouseRegion` instead of the focus highlight, which stays off until the app has
  seen a mouse press: that is why a row could look dead on the way in. The
  surface is the page's own paper rather than a white card, the separator above
  "Add a category" is a gap, and the current choice is tinted `wash` with a tick.
  `choice_field_test.dart` fails if a row stops lighting up under the pointer,
  and it does so with a plain mouse, not a forced highlight mode.
- **The frame is one surface.** The rail is the paper, not a tinted column with a
  stroke beside it, and the top bar keeps no rule either: spacing alone separates
  the navigation from the page, the way a video site's menu does. The account row
  lost the line above it too.

`AppField`, `AppTextField`, `AppCheckRow` and `QtyStepper` are primitives now,
and the next form gets the same labels, hints and focus rings by using them.
`product_form_test.dart`, `form_fields_test.dart`, `barcode_prompt_test.dart`,
`name_prompt_test.dart`, `product_prefs_test.dart` and the core
`barcodes_test.dart` / `catalogue_test.dart` cover the behaviour; the inventory
flow tests in `stock_test.dart` now drive the form by its keys.

### The product page, answered · `polish/product-detail`

The owner read the old page and said the details were not good, with the reports
page as the example to follow. The page now uses that page's grammar instead of
inventing a second one:

- **The name leads.** The page opens on the product it is about: the category as
  an eyebrow over the name in `pageTitle`, and a quiet chip instead of an action
  row when the product is no longer sold. The four figures follow, not lead.
- **Numbers next, in a strip.** `StatStrip` and `StatTile`: on hand (the lead
  tile, red at or below the reorder point, which its memo names), selling price,
  margin per unit with its share of the price, and stock value at cost. Four
  tiles, because a fifth leaves a hole in the six-column grid at desktop width.
- **Then panels, not one card of everything.** "Where it is", "What it is" and
  "Stock history" are `AppPanel`s whose rows are separated by a hairline, the way
  the reports page separates outlets and categories. Counts are right-aligned in
  `figure`, so the eye compares them down a column.
- **Where it is** keeps one line per outlet and adds its share ("75% of the
  stock"), so two shelves read as a split rather than two unrelated numbers.
- **What it is** is the specification list: unit, cost price, barcode in tabular
  figures, and the date it was added. Category moved up to the eyebrow; the prices
  live in the strip and the sold/not-sold state in the heading, so nothing is said
  twice.
- **Stock history** is unchanged in behaviour; it now sits under the same panel
  grammar as the rest of the page.

### The stock screen says what it is for · `feat/stock-actions`

The owner opened the stock screen from a product and could not tell what it was
asking: three chips ("Received", "Returned", "Damaged or lost") named the ledger,
and nothing on the page said the words *add*, *remove* or *transfer*. The page
now leads with the errand and keeps the reports grammar around it:

- **The product leads**, as on its own page: the word "Stock" as an eyebrow, the
  name in `pageTitle`, then one line saying stock is counted outlet by outlet and
  every change is kept in the history.
- **"On the shelf"** reuses `StockBreakdown`, so the same per-outlet rows and
  shares a person saw on the product page are the numbers the change acts on.
- **"Record a change"** is three named rows, each an icon, the verb and the
  sentence that explains it: **Add stock** (goods arriving: a purchase, a return,
  a count that was too low), **Remove stock** (damage, loss, a count that was too
  high), **Transfer stock** (carry stock to another shop; owner only). The reason
  chips now appear *inside* the errand, so "Damaged or lost" is never offered
  while adding.
- **The button names the outcome.** "Add to Main Road", "Remove from Main Road",
  "Transfer to Station Road" instead of "Save", and the transfer asks for the
  source before it draws the destination, so the same outlet name never appears
  twice on the page.
- **A `+`/`−` bank-style layout is not used**: a shopkeeper still reads one count
  per errand, and the quantity and note fields sit side by side on a desk and
  stack under 520 px.

`stock_test.dart` drives the intents by key and checks each one's ledger row
(purchase, waste, adjustment, transfer), the "more cannot leave than is on the
shelf" guard, and that an employee sees add and remove but not transfer.

### The team tab is a strip and tables · `feat/stock-actions`

Same complaint as the product page: white boxes holding stacked label/value rows.
It now follows the reports page:

- **Four tiles first** — people, owners, waiting decisions, open keys — so the
  page answers before any list does.
- **People and Keys are `AppTable`s**, with real columns (person, role, joined,
  access; code, role, expires, revoke) under one header instead of a card of rows.
- **Approval queues stay panels** and only appear when something is waiting, so
  the page is not three empty boxes on a quiet day.
- **The business footer is a closing line on the paper**, not another card: a
  rule, a heading, one sentence about what leaving means, and the button.

### One margin, quiet approvals, and one role chip · `feat/stock-actions`

A pass over eight screenshots, fixing each issue in the shared component rather
than on one screen:

- **One horizontal margin everywhere.** `PageScaffold.defaultMaxWidth` is now
  unbounded and pages are top-centred, so Inventory, Team, Reports and the rest
  start at the same gutter from the rail and end at the same margin from the
  window edge as the dashboard. The old 1280 px cap left an extra blank column on
  a wide monitor. `page_scaffold_test.dart` checks both margins at 1920 px.
- **Approvals are quiet.** A new `ApprovalRow` puts the details on the left and
  the actions against the right edge on wide layouts and stacks them under the
  text below 560 px. Rows have no hover fill; the panel header's hover is clipped
  to the same squircle as the card, and the "Open >" affordance is gone.
- **Tick and cross instead of words.** A new `ApprovalActions` uses ghost 48×48
  icon buttons (`check` / `x`) with 16 px between them, no resting background
  and a squircle focus ring; the semantics still say "Approve <name>" and
  "Decline <name>". Used by Waiting to join and Catalogue changes on Team.
- **One role chip beside the name.** A new `RoleChip` / `NameWithRole` pair
  draws the Employee or Co-owner badge right after the name, in the approval
  queues and on a freshly generated key. The key buttons (Employee, Co-owner)
  are both outline buttons, and the new key keeps its chip and Copy button on one
  wrap-safe line at 320 px and 200 % text.
- **The rail leads with the wordmark.** `BrandMark` gained `showMark` and
  `titleSize`; the sidebar drops the logo tile and sets "GStock" at 26 px.
  Sign-in and onboarding keep the full lockup.
- **Tables fit phone widths.** `AppTable` gained `stackBelow`; under 520 px the
  People table turns each record into one labelled block instead of clipping the
  Access column, and the Access column is right-aligned on a desk.
- **Catalogue changes fill their panel.** Both approval columns stretch from the
  heading's left edge, and the stray `Â·` separator is a plain `·`.

`team_screen_test.dart`, `dashboard_test.dart`, `shell_test.dart` and
`page_scaffold_test.dart` cover the row shape, the quiet hover, the icon
actions, the role chips, the outline key buttons, the narrow key layout, the
phone table and the shared margins.

### One control height, organized phone actions, and a scored comparison · `polish/consistent-controls-and-reports`

A pass over four more screenshots, again fixing the shared component or theme:

- **One control height everywhere.** `AppTheme.controlHeight` (48) drives every
  button theme, the icon button size and input constraints. Border strokes sit
  outside the control box so outlined, filled and focused buttons all stay 48 px
  tall instead of growing by two pixels; Scan now matches its field exactly and
  the stray 40/52 px controls are normalised.
- **Phone actions are one column.** Below 900 px `PageScaffold.actions` stacks
  full-width controls in order with one gap, rather than wrapping ragged rows.
  Secondary actions across pages use one outline style and one primary action
  leads; `ChoiceChips` uses the secondary fill for the selected state
  everywhere; every disabled button now sets `enabled: false` so it dims
  consistently.
- **Keys can be revoked on a phone.** A freshly generated key card now carries
  its own Revoke button beside Copy, existing keys expose the same outlined
  Revoke action, and the Keys table stacks below 520 px so expiry and the button
  stay on screen. `createKey` returns the created `BusinessKey`, revoked and
  expired keys are filtered out, and the fresh key is not duplicated in the
  table underneath.
- **Outlet comparison reads like a report.** Each shop gets a scorecard led by
  revenue, a share bar with its printed percentage, and a ruled metric grid
  (margin rate, receipts, average items per sale, stock value, reorder alert)
  instead of a generic label/value list, with one semantics sentence per shop.

`app_theme_test.dart`, `form_fields_test.dart`, `sales_test.dart`,
`page_scaffold_test.dart`, `team_screen_test.dart` and `reports_test.dart` cover
the shared height, action column, choice styles, phone key revocation and the
comparison layout.

### One compact action row on every page · `fix/compact-action-rows`

Follow-up to the product-page actions: every `PageScaffold` action now uses the
shared `PageAction`, which keeps its label on a desk but becomes a compact 48 px
icon control on a phone. The phone action row stays on one line to the right of
the back link instead of stacking full-width buttons.

- **Inventory:** Import, Labels, Prices, Stock ledger and Add product are five
  compact icons on one line, with Add product as the filled primary control and
  the rest outlined. They fit a 320 px phone.
- **All other page action bars:** Open file / Review, Use suggestions / Copy
  list, Stock ledger plus period chips, Receipt, Export PDF, Refresh and Add
  outlet use the same compact rendering. ChoiceChips period selectors stay
  labelled chips because a period needs its words.
- **Accessibility:** each compact action keeps its tooltip and screen-reader
  label; disabled states dim both forms. At 200 % text, a back link and actions
  separate rather than overflow.

`page_scaffold_test.dart` covers the compact icon row, back link alignment, all
five inventory icons at 320 px, and the wide labelled row.

### Compact detail actions and a quieter top bar · `polish/compact-product-actions`

- **No logomark in the phone top bar.** The page name starts at the bar's own
  gutter; the wordmark remains in the sidebar and account dialog.
- **Back link alignment.** `AppBackButton` centres its arrow and label on the
  same 48 px line with a tighter label height.
- **Product actions as compact icons.** Stock, Edit and Remove are reusable
  `AppIconAction` 48 px outline controls beside the product name on the same
  line, with tooltips and screen-reader labels. Remove is a red outline and red
  trash icon on paper, never a filled red block. The product name is 28 px so
  the three controls fit on a phone.
- **Space instead of boxes for product figures.** `MetricFigure` is a borderless
  ruled figure shared by the product page and the outlet comparison; the
  product page no longer puts its four headline numbers in white cards.

`detail_actions_test.dart` covers the phone top bar, back-link centring,
same-line compact actions, the outline destructive style, 200 % text and the
absence of boxed stat tiles; product-page navigation tests follow the icons.

### Product-wise pricing · `feat/product-pricing`

Each product now chooses **Margin** or **Discount** in its form. Margin shows
MRP, GST, Margin % and Purchase cost; Discount shows MRP, GST, Selling discount
% and Purchasing discount %. The form recalculates the selling price and
purchase cost live, validates the percentages, keeps the chosen configuration
when a product is reopened, and never mixes the two methods on one product.

The calculation lives once in `packages/core/lib/src/tenancy/product_pricing.dart`
and once in SQL helpers (`pricing_selling_price_paise`,
`pricing_purchasing_price_paise`). `price_paise` and `cost_paise` remain the
computed figures every sale, receipt, report, stock value, label and restock
screen reads. Existing products are migrated to Margin with MRP = their old
selling price, 0 % margin and 0 % GST, preserving their numbers; legacy CSV
imports map the old `cost`/`price` columns the same way and optional pricing
columns are accepted. Bulk price changes scale MRP and recalculate both figures.

`product_pricing_test.dart`, `product_form_test.dart`, `pricing_test.dart`,
`import_test.dart` and `preview_store_test.dart` cover the formulas, ranges,
method switching, live preview, persistence, edit retention, imports and bulk
recalculation. The schema change is in
`supabase/migrations/20261221120000_product_pricing.sql`; its update grant adds
the new columns alongside the existing column-level product grants.

### Centre scan action on the phone tab bar · `feat/bottom-bar-scan`

- **The phone tab bar splits around one filled Scan control.** Dashboard,
  Sales and Inventory lead it; Reports, Team and Outlets follow it for an
  owner, while an employee keeps four destinations around it. Below 360 px
  the owner's last three destinations fold into a More sheet so every target
  keeps its 48 px minimum.
- **One tap scans into the sale basket.** The centre action opens the camera
  scanner; the code it reads is queued in `pendingSaleScansProvider`, Sales
  opens, and the till drains the queue once the catalogue is ready. Known
  barcodes add or increment a basket line, while unknown codes land on the
  till with the existing "Add it" row. Scanning again from the till
  increments the same line, and the scan queue survives the route change.
- **Shared scanner seam.** `barcodeScannerProvider` wraps
  `showBarcodeScanner` so widget tests can supply a code without a camera.

`bottom_bar_test.dart` covers the centred blue action, role-shaped
destinations, the 320 px More sheet, one-tap camera opening, scan-to-basket
from another tab, repeat scans on the till and unknown codes; the existing
accessibility and palette tests stay green.

### Sale-first search and product add-to-cart · `feat/sale-first-workflow`

Classified as **Box 1 — High priority + Urgent (Sell now)** in
[`docs/WORKFLOW.md`](WORKFLOW.md). The first workflow pass sets out the four
priority boxes and builds the two remaining one-tap entries into the sale.

- **Home-page product search.** A search bar at the top of the dashboard body
  matches active products by name or barcode using the shared
  `productMatchesQuery` rule. A result opens the product page with Back naming
  Dashboard; an empty query leaves the dashboard untouched.
- **Product page sell control.** Active products carry an Add to cart button
  with the chosen outlet's shelf count. Once in the sale, minus and plus step
  the quantity in place; minus at one removes the line, plus stops at shelf
  stock, and a product with none at this outlet cannot be added.
- **One shared sale basket.** `saleBasketProvider` and
  `selectedSaleOutletProvider` hold the sale outside the Sales screen, so a
  product added from search, a scan from the tab bar and the till's picker all
  collect into the same basket; recording clears it.
- **Workflow rule.** `docs/WORKFLOW.md` records the four boxes, the current
  classification of key actions (including Udhar as Box 2, upcoming) and the
  rule that every new feature is classified before implementation.

`catalogue_test.dart`, `dashboard_search_test.dart` and `product_sale_test.dart`
cover the search rule, the top-of-home search, opening a product and returning
to Dashboard, add/step/remove, shelf limits, out-of-stock refusal, 200 % text
and the full search → product → add → Sales basket path.

### Search takeover, top-bar cart and the cash-receipt PDF · `feat/search-cart-bill`

Classified as **Box 1 — High priority + Urgent (Sell now)** in
[`docs/WORKFLOW.md`](WORKFLOW.md).

- **Inputs sit balanced.** The text box line is 24 px between two 12 px
  paddings, so single-line fields are exactly 48 px with equal space above and
  below the glyphs instead of a few pixels hanging at the bottom.
- **Search takes over the home page.** While a query is present the results
  replace the dashboard below the search bar (the phone reference pattern)
  instead of inserting a panel above the stock hero; clearing the query brings
  the dashboard back.
- **Search results add straight to the cart.** The right side of each result is
  an Add button (disabled for no outlet, no stock or shelf ceiling) instead of a
  price. Adding keeps the results and query in place so the next product can be
  searched immediately; tapping the row still opens the product page.
- **Top-bar cart.** A cart button in the top bar shows the live total item
  count (fractional units included, capped display at 99+) and opens Sales.
  It updates on every add, remove, quantity edit, scan and sale.
- **Record sale opens the bill.** `recordSale` returns the new sale id; the till
  navigates straight to its bill with Back naming Sales, so the receipt is one
  tap away. Employees still see the bill without cost or margin.
- **Cash-receipt PDF layout.** The receipt PDF now follows the supplied slip
  design: centred uppercase business heading with outlet line, star rules,
  `CASH RECEIPT` title, `Description` / `Price` item list with quantity, bold
  total with item/payment details, sale reference block, `THANK YOU!`, and a
  Code 128 barcode at the bottom. It still prints the stored sale, never a
  fresh repricing.

`form_fields_test.dart`, `app_theme_test.dart`, `dashboard_search_test.dart`
and `sales_test.dart` cover the input centring, the search takeover and direct
Add, the top-bar cart and removal count, and recording a sale opening its bill
with the receipt action; `receipt_test.dart` and `bills_test.dart` keep the PDF
and bill page covered.

### Search results without a card, a shared quantity stepper and quiet +/− controls · `polish/search-results-stepper`

- **Results sit on the page.** The home search results are a plain list with
  hairlines, not a rounded surface card; searching still takes over the page
  below the search bar.
- **Add becomes − quantity +.** Once a product has a line in the basket, its
  Add button in the search results is replaced by the same quantity stepper as
  the product page, updating the top-bar cart count live. Stepping to zero
  brings Add back.
- **No pointer tooltip on quantity buttons.** `AppIconAction` can now suppress
  its tooltip (`showTooltip: false`); both product-page and search steppers keep
  their screen-reader labels but no longer pop "Increase"/"Decrease" on press.
- **Stepper proportions.** The minus and plus are 40 px visual controls with a
  full 48 px tap target around each, separated from the quantity and each other
  by a wider 12 px gap.

`dashboard_search_test.dart` and `product_sale_test.dart` cover the box-free
results list, the Add → stepper swap with +/− updates, and the absence of a
tooltip inside the sale control.

### Scannable barcode at the end of the product page · `feat/product-page-barcode`

- **Code 128 strip at the very bottom.** After the stock history panel, a
  product with a printable barcode now ends with a scannable barcode strip and
  its digits, using the same encoder as labels and receipts.
- **Always ink on a light plate.** The strip stays white with dark bars in both
  themes so a physical scanner can read it; it carries a spoken
  `Barcode <code>` label for screen readers.
- **No barcode, no strip.** Products without a printable barcode do not get an
  empty bottom panel.

`product_barcode_test.dart` covers the bottom placement, the barcode semantics
and code, the no-barcode case and 200 % text on a phone.

### One search bar at the till and the basket straight underneath · `refactor/sales-search-basket`

- **The home search bar replaces the Sales picker.** The Sales page now uses the
  same `ProductSearch` control as the home page: search by name or barcode,
  Add, and step the quantity with the shared − / + stepper. The old "Add items"
  panel, long full-catalogue list and the extra camera button beside the field
  are gone; the centre Scan button in the navigation bar is the only scanner
  control.
- **The basket sits directly below.** With the query empty the basket is right
  under the search bar instead of after a thousand-product list. Typing takes
  over the area below the bar with matching results, and clearing the query
  brings the basket back.
- **Unknown scans still have a way out.** A code that matches no product shows a
  compact "not in the catalogue — Add it" row under the search field and opens
  the product form with Back returning to the till.
- **Results open the product page with Back naming Sales.** `ProductSearch`
  takes the page it is embedded in and the product route names Sales rather than
  Inventory when opened from the till.

`dashboard_search_test.dart`, `sales_test.dart` and `bottom_bar_test.dart`
cover the shared search bar, Add/stepper at the till, no duplicate camera
button, unknown-code row, scans into the basket and the basket returning under
the bar.

### Cart chip overlay, a focused Sales page and recent-sales filters · `refactor/sales-cart-chip`

- **Sales is search and history only.** The Sales page now opens with the home
  search bar and shows search results while typing, or recent sales when the
  query is empty. The basket panel and Selling from outlet choice moved out of
  this page entirely.
- **A separate Cart page.** `/sales/cart` holds the outlet choice, basket lines,
  quantities, shelf notes and Record sale. The top-bar cart button, the floating
  cart chip and bottom-bar Scan all reach it; Back names Sales; recording opens
  the bill as before.
- **Persistent Zomato-style cart chip.** While the basket has items, a floating
  pill sits over the page body across the app (above the phone bottom bar,
  bottom-right on desktop), showing the live item count and total with a View
  cart action. Its X dismisses it; any add, remove or quantity change brings it
  back, and it is hidden on the Cart page itself.
- **More breathing room for results.** The gap between the search bar and its
  results increased so the list no longer feels crowded against the field.
- **Recent sales sorting and filters.** The recent-sales panel now has Period
  (All, Today, 7 days, 30 days), Outlet (All outlets and each outlet) and Sort
  (Newest, Oldest, Highest, Lowest) choices, with an empty-match state when a
  filter combination finds nothing.

`cart_chip_test.dart`, `sales_recent_test.dart`, `sales_test.dart`,
`dashboard_search_test.dart`, `bottom_bar_test.dart` and `routing_test.dart`
cover the focused Sales page, the cart chip lifecycle, cart checkout, searching
and adding, scanner handoff, unknown codes and the recent-sales filters and
sorting.

### Minimal launch screen and motion audit — `polish/launch-motion`

- **Minimal splash.** The launch state is paper, the centered GStock brand
  lockup and one short fade; the drawing rule and staggered children are gone.
  The web HTML shell and Android launch drawables/system splash use the same
  paper and mark, so launch no longer flashes white.
- **One motion vocabulary.** `Motion` is back to the documented 100 ms feedback,
  180 ms transitions and 260 ms entrances. Page reveals run as one short settle
  per page with no section stagger.
- **Reduced motion everywhere.** Dialogs, toasts, popovers, tooltips, switches
  and checkboxes now share the motion helpers and honor reduced motion. The
  chart and pull-to-refresh settle immediately if reduced motion is switched on
  while they are animating.

`motion_test.dart` covers the timings, the minimal splash, reduced-motion
splash, dialogs and page entrance; `pull_to_refresh_test.dart` covers the
reduced-motion refresh settle.

### Wide cart strip with inline remove confirmation - `feat/cart-chip-remove`

- **Full-width cart strip.** The floating chip now fills the available phone
  width (capped on desktop) as a bottom strip, with the live sale summary on
  the left, a filled View cart pill and the X on the right.
- **Confirmation in the same chip.** Tapping X slides the strip left and
  reveals a destructive Remove action in place, matching the reference
  interaction. Tapping X again cancels, changing the basket resets it, and
  Remove clears the current sale.
- **Visible above the keyboard.** While the on-screen keyboard is open, the
  phone tab bar steps aside and the strip anchors just above the keyboard, so
  adding a product while searching gives immediate cart feedback. Closing the
  keyboard restores the tab bar and resting position.
- **No dismiss-only state.** The old snapshot dismissal is gone; the strip is
  visible whenever the sale has items outside the Cart page.

`cart_chip_test.dart` covers the full-width layout, the three strip zones, the
slide-to-confirm cancel and remove flow, resetting on basket changes, opening
the Cart page, lifting above an open keyboard and 200 % text on a 320 px phone.

### One Cart page, Manage and Account pages - `feat/shell-restructure`

- **Cart replaces Sales.** The Sales page and Sales tab are gone. `/cart` is
  the single sell-and-checkout page with the shared home-page `ProductSearch`
  above the outlet choice and basket; old sales links redirect there. Sales
  history stays under Reports.
- **Manage merges Team and Outlets.** One owner-only page holds approvals,
  people, keys and outlets (with Add outlet at the top), and `/team` +
  `/outlets` redirect there. Pending approvals/requests show as a count chip on
  the Manage icon in the rail and phone bar; the top-bar bell is removed.
- **Account is a full page.** The account button and rail account row open
  `/account` instead of a dialog. It carries linked accounts and switching,
  add account, sign out, Light/Dark appearance moved from the top bar, and the
  update card when available. Onboarding/console open the same page.
- **Quieter top bar.** Only title, cart count and account remain; theme and bell
  shortcuts are gone.

`routing_test.dart`, `bottom_bar_test.dart`, `shell_test.dart`,
`accounts_test.dart`, `sales_test.dart`, `bills_test.dart`, `squircle_test.dart`
and `team_screen_test.dart` cover the new navigation, redirects, Manage merge,
account page, cart search, approve-chip badge and theme control.

### A freer Cart page - `polish/cart-free-basket`

- **No redundant back row.** The Cart page no longer draws its own Back button
  and blue rule under the app bar; the app bar title names the page and the
  system/browser back handles navigation, leaving the search field first.
- **Shared quantity stepper in the basket.** Each basket line now uses the same
  minus / live quantity / plus `SaleQuantityStepper` as search and the product
  page, with the plus stopping at the chosen outlet's shelf limit. The X still
  removes a line.
- **Basket on the paper.** The basket is no longer wrapped in an `AppPanel`
  card: its eyebrow heading, item count, hairline rows, total and Record sale
  button sit directly on the page background.

`sales_test.dart` covers the removed back row, the box-free basket, the shared
stepper and its shelf ceiling, and 200% text on a 320 px phone.

### Unified mobile pages and patch-first updates - `polish/unified-pages-and-patch-updates`

- **No Back row or rule on phones.** `PageScaffold` drops the leading Back button,
  the hairline and the blue rule below 900 px; the top bar already names the page and
  the platform back gesture handles navigation. The system back also carries the
  opener hint on nested pages, so a product opened from dashboard search returns to
  the dashboard.
- **One action grammar.** Page actions always live in the shared action row (compact
  48 px icons on a phone, labelled buttons on a desk) and never mix with filters.
  Filters are quiet tab strips (`ChoiceChips`) with a blue underline, placed in the
  page filter area or their own panel; outlet pickers and the developer console tabs
  use the same control instead of secondary buttons.
- **Stats sit free on the paper.** `StatTile` cards lost their `AppSurface` boxes and
  generous padding, keeping the eyebrow/large figure/memo hierarchy and the lead or
  alert rule. Dashboard, Reports and Manage stat strips now take the height of their
  type instead of a row of boxes.
- **Patch-first Android updates.** The update card now asks Shorebird for a Dart patch
  before any APK. A patch shows "Download update" then "Restart app" and applies on
  the next cold start with nothing reinstalled; a full APK is reserved for native
  changes advertised by `latest.json`. Merging Dart/UI work to `main` runs
  **Patch Android** automatically against the release in `apps/mobile/pubspec.yaml`.

`page_scaffold_test.dart`, `detail_actions_test.dart`, `dashboard_search_test.dart`,
`update_patch_test.dart`, `update_dialog_test.dart` and `version_chip_test.dart` cover
the unified page layout, filter tabs, free stats, patch download/restart flow and
APK fallback.

### I10 — A line that is not in the catalogue · `feat/ad-hoc-line`

The reference's best product decision: a counter must be able to sell something
that is not in the catalogue. It shipped it behind one client-side boolean
(F-12), so the database could not tell the two kinds of line apart.

- `sale_items.product_id` becomes nullable with a `description` snapshot;
  `record_sale` accepts such lines and writes no movement for them.
- The picker offers "Add a typed item": name, price, quantity, clearly marked.
- The receipt says "not from stock" on that line; reports count the revenue and
  treat its cost as unknown rather than zero.
- Owner decision needed, because a typed line has no margin.

### I11 — Reorder policy in three levels · `feat/reorder-policy`

The reference's three-level resolution is genuinely good (§10.6) and it
implemented it with three real brand names baked into a regex. We keep the rule
and drop the brands.

- Resolution: the product's own point, else the longest matching series rule,
  else the business default. Series match is prefix plus word boundary, so `A`
  covers `A-15` but not `Adapter`.
- Series rules and the default live on the business, editable by an owner.
- The product page says which rule decided its line ("5, from series A"), and
  restock groups by the rule that applied.
- The restock list prints as a PDF, so a plan survives leaving the screen.

### I12 — Catalogue and stock exports · `feat/catalogue-export`

- The catalogue as a PDF and as a spreadsheet: product, category, unit, price,
  cost, per-outlet counts, total, stock value.
- The stock report as a PDF for the accountant.
- Same Geist face and the same share/save path as receipts, so Indic names
  render (the reference's F-10) and nothing new is learnt.

### I13 — Inventory that remembers its view · `feat/inventory-view`

- Click a column to sort; the sort and the filters are remembered per business
  in `SharedPreferences`, the way the restock draft already is.
- No schema change, no new dependency.

### I14 — Business settings · `feat/business-settings`

Rename the business, set the default low line, and reach the series rules —
the things the reference scattered across an Account tab with no roles.

### I15 — Password reset · `feat/password-reset`

`resetPasswordForEmail` with a deep link on web and app. The reference had a
forgot-password link; we have none in the app.

Later, if wanted: suppliers, purchase orders, stocktakes, xlsx import.

## How we work

- Every feature, fix and design request is classified into the four priority
  boxes in `docs/WORKFLOW.md` before it is built; the box decides when it ships
  and where it lives in the interface.
- One branch per increment (`feat/…`), commits as the owner's address.
- Pure logic in `packages/core` gets a failing test first; UI gets a widget test
  for its states.
- Each increment keeps the palette and accessibility tests green, and is
  checked at 390 px and 1440 px in the preview.
- Merge to `main` only on the owner's confirmation.
