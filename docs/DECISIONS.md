# Decisions

Lightweight decision records. Each entry states the choice, the reasoning, and what
would change our mind. Add new ones at the bottom instead of editing history.

---

## 1. Backend and database: Supabase (Postgres), not Firebase

**Recommended, not yet wired.** Supabase is the better fit; Firebase is the wrong
primitive for this domain even though it is free at your scale.

| | Firebase (Spark) | Supabase (Free) |
|---|---|---|
| Model | Document (Firestore) | Relational (Postgres) |
| Free data | 1 GiB, 50k reads/day, 20k writes/day | 500 MB DB, unlimited API requests |
| Server logic | **Cloud Functions need the Blaze plan - card required** | Edge Functions included, no card |
| Reporting | No joins, no aggregates; aggregates are billable reads | Full SQL: joins, window functions, `GROUP BY` |
| Access control | Security rules per document | Row Level Security in the database |
| Realtime | Yes | Yes |
| Exit path | Rewrite required | It is just Postgres |

**Why Postgres.** The domain is inherently relational: tenant -> users -> roles ->
devices -> scan events -> inventory movements. Reports ("stock per location last 7 days",
"who scanned what") are `GROUP BY` queries, not client-side aggregation over thousands of
documents. Firestore would force denormalisation now and a migration later.

**Why RLS matters here.** With several employee accounts on one tenant, permissions belong
in the database, not in client code. `scan_events` policies can scope every read and write
by authenticated user and role - that is Tier 0 logic, updatable without touching the app.

**Cost is not the deciding factor.** 20k Firestore writes/day is plenty for one customer.
The problem is modelling and reporting, and Cloud Functions being paywalled behind a card
on an otherwise free project.

**Use Firebase anyway if:** the app must work offline-first on unreliable warehouse Wi-Fi
(Firestore's offline cache is excellent), or you want FCM push plus Crashlytics in one
place. Even then you can keep Postgres and add FCM alone - push notifications are free and
independent of the database.

**Free-tier caveats:** Supabase free projects pause after 7 days of inactivity (a dashboard
click to resume, and a daily-used app never pauses). Limits on both sides change - re-check
before launch.

---

## 2. UI: shadcn_ui (Astryx dropped)

The UI kit is **`shadcn_ui`** - the Flutter port of shadcn/ui, MIT-licensed. It ships
~60 ready components (button, input, card, badge, dialog, table, toast, ...) plus the
Lucide icon set, so components are imports instead of hand-built widgets.

Astryx (`meta/astryx`) was the original preference, but it is React 19 + StyleX with no
Flutter build - none of its components could run inside a Flutter widget tree. Rather
than re-implement its design language as custom Flutter widgets, we use a Flutter-native
design system.

**What stays ours.** `packages/app_shared/lib/src/theme/app_theme.dart` is the single
theme entry point: brightness, colour scheme, radius and the 4px `Space` scale. Components
read it via `ShadTheme.of(context)`, so palette or radius changes are one file.

**Brand tokens.** Blue `#07366E` is the accent (`primary`, links, focus ring, active nav)
and red `#D61C20` is reserved for problems: destructive actions, out-of-stock, alerts.
Light is the default theme with warm paper `#F7F3EB` behind raised cards `#FFFDF8`;
dark is opt-in via the top-bar toggle, using `#2E6BBF` because the deep blue has too little
contrast on a dark surface. Charts use brand blue only: the revenue trend is one line in
`primary`, and where a chart needs to separate categories it uses a blue ramp
(`ChartPalette`) rather than random hues, so red keeps its single meaning. Change the two
constants in `BrandColor` to re-skin the app.

**Colour proportion: 60-30-10.** Paper carries about 60 % of a screen, cards about 30 %,
and blue about 10 %. The accent is never a page-sized fill: an earlier build washed whole
panels (`#E9EEF5`) in blue and the page read as a blue page with cream gaps. The stock
hero is the one deliberate exception-that-proves-the-rule: a solid `#07366E` figure block
on roughly a tenth of the frame, with its number reversed to card cream. `wash` survives
only for small insets (scanner viewport, chips), and `palette_test.dart` measures a
rendered dashboard and fails if the accent outgrows 16 % of the frame.

**No Material in our code.** `ShadApp` sits on `package:flutter/widgets.dart`, and our files
import only `flutter/widgets.dart` + `shadcn_ui`. `ShadInput` is built on `EditableText`,
not `TextField`, so the scan field is fully shadcn-styled. Icons come from Lucide, not
Material Icons (`uses-material-design: false`).

**Cost of the choice:** shadcn_ui's component API differs from Material's, and custom
composites are still Flutter work. Nothing else in the stack changes.

---

## 3. Updates: three tiers, not one

| Tier | What changes | Mechanism | User experience |
|---|---|---|---|
| 0 | Logic, limits, roles, copy | Server + remote config | instant, invisible |
| 1 | Any Dart/UI change (~95%) | Shorebird `patch` | silent, next launch |
| 2 | New plugin / permission / SDK | self-hosted APK + in-app updater | "Update available" dialog |
| 3 | Store review | not needed on Android for this customer | - |

Desktop is web, so deploy *is* the update. Android supports tiers 1-2 with no Play Store.
iOS supports neither: Ad Hoc profiles expire in 12 months and Apple 2.5.2 forbids in-app
self-update. iOS distribution means TestFlight or Business Manager, a Mac and a $99/yr
account.

Only the newest APK is published, so a phone that skipped several releases still installs
once. `latest.json` carries a short `releases` history built from the recent tags, and the
prompt lists every note newer than the installed build, so that one install explains what
was missed. On an unmetered link the APK is fetched ahead of the tap ("Preparing"), so
Install goes straight to Android's installer; on mobile data it waits for the tap. A
skipped release is never patched separately - the APK is the catch-up, then patches resume
from that version.

---

## 4. Layering: pure domain, shared UI, thin shells

`app_core` has no Flutter dependency. That keeps domain logic unit-testable in plain Dart
and lets a Dart backend import the same models, so the API contract cannot silently drift.
`app_shared` holds everything Flutter-specific that two apps would otherwise duplicate.
`apps/*` contain only entry points and platform chrome.

**Trigger for splitting further:** when a screen's tests need a database or network double,
introduce a repository interface - not before.

---

## 5. State and dependency injection: Riverpod

Chosen over `setState`/`InheritedWidget` because session, tenant and scan state must be
read from many screens, and because provider overrides make widget tests trivial. Chosen
over BLoC because the boilerplate is not justified at this size.

**Measured benefit:** both apps previously duplicated subscription lifecycle and history
state. It now exists once, in `scanHistoryProvider`.

---

## 6. Renaming the placeholders

1. `name:` in each `pubspec.yaml`, the `app_core:`/`app_shared:` path dependencies, and the
   `workspace:` list in the root pubspec.
2. Android: `applicationId` in `apps/mobile/android/app/build.gradle.kts`.
   iOS: `PRODUCT_BUNDLE_IDENTIFIER` in `apps/mobile/ios/Runner.xcodeproj`.
3. Web: `<title>` and `name`/`short_name` in `apps/web/web/manifest.json`.
4. Dart imports follow package names, so a rename touches every `package:app_core/` import.
   `dart fix` cannot do this - use a search/replace across `lib/` and `test/`.

---

## 7. Interaction rules: three durations, 48 px targets, text that may wrap

**Motion.** `theme/motion.dart` holds the only three durations in the app: 100 ms for
feedback, 180 ms for state changes and 260 ms for entrances, on the Material standard and
emphasized curves. Widgets ask for `Motion.of(context, Motion.base)`, which returns
`Duration.zero` when the platform reports reduced motion, so nothing needs a second
code path. The revenue line draws itself once on entry and then holds still - no
loops, stagger or shimmer.

**Targets.** Every tappable thing is at least 48x48 logical pixels. That includes text
links and the version chip, which stays a small pill inside a 48 px target rather than
growing to button size.

**Text may wrap; it may not clip.** At 200 % scaling, rows with a label and a value
stack, panels with a title and a trailing control stack their header, and the KPI grid
drops to one column once `textScalerOf(context).scale(14) > 19`. Buttons use
`ButtonLabel`, a `Flexible` + `FittedBox(scaleDown)` pair, because `ShadButton`'s inner
row gives non-flex children unbounded width. `accessibility_test.dart` asserts no
overflow at 320, 390 and 1280 px.

**What would change our mind:** a motion spec from the owner that needs more than three
timings, or evidence that stacking hurts more than it helps on the phones this shop
actually uses.

---

## 8. Contrast: the accent is lifted per surface, and red keeps one meaning

`#07366E` measures 5.6:1 on white but 3.58:1 on the dark `#08111E` background; `#D61C20`
measures 3.37:1 there. Both fail WCAG AA for text. The palette therefore carries
`blueOnDark #2E6BBF`, `redOnDark #FF7A7D` (6.9:1) and `linkOnDark #8FB6E6` (8.3:1), and
screens ask `theme.dangerText` / `theme.link` instead of naming a hex. shadcn draws
outline and ghost button labels in `primary`, so those two button themes override their
label colour in dark; without it every secondary button fails AA.

Red stays reserved for a problem or a destructive action and amber for the update chip,
so a colour never carries meaning on its own. The contrast guideline in
`accessibility_test.dart` renders the app in both themes and fails on any text pair
below AA.

**What would change our mind:** a palette that reaches AA on both surfaces without
extra tokens, or a brand that accepts a documented exception for decorative text.

---

## 9. Product name: GStock

The product, launcher label, web title and wordmark are **GStock**. The identifier is
`com.gstock.app` on both platforms (Android `applicationId` and `namespace`, iOS
`PRODUCT_BUNDLE_IDENTIFIER`). This replaced `com.placeholder.app_mobile` /
`com.placeholder.appMobile` at `0.1.0+7`.

Android ties updates to that identifier: the +6 installs are a different app and cannot
receive +7 as an update. They are replaced once by installing +7 and removing the old
entry. That is the whole cost of renaming now, and it only grows with installs.

Two kinds of names were deliberately left alone:

- **Internal Dart packages** (`app_core`, `app_shared`, `app_mobile`) are not visible to
  a customer; renaming them touches every import and the workspace list for no gain.
- **Live infrastructure** keeps its original name: the Cloudflare Pages projects
  (`stockly-demo`, `stockly-releases`), the manifest and APK paths compiled into
  published builds, the Supabase `project_id`, the Shorebird app id and the keystore
  alias. Changing those is a migration with its own release, not a find-and-replace;
  the old manifest URL in particular must keep answering or installed phones stop
  seeing updates.

**What would change our mind:** a registered domain that fixes a different reverse-DNS
id, or a Play listing that requires a fresh package name.

---

## 10. App icon: one source, generated per platform

The launcher icon, iOS app icon, web icons and favicon all come from
`branding/app-icon.png` through `scripts/generate-icons.py`. Nothing under
`apps/` is hand-edited: five platforms at fifteen sizes drift apart within a
release or two, and a mismatch between the Android launcher and the home-screen
web app is visible to the same person on the same desk.

Two choices are worth recording:

- **White, not navy.** The supplied art is a navy mark with a red orbit on white.
  Inverting it onto a navy tile would read better on some launchers and would
  also make the red mean "brand" and "problem" in the same session, which §8
  cannot survive. The tile keeps the art's own ground.
- **An adaptive icon, not just legacy PNGs.** Android 8+ masks whatever it is
  given, and the mark is 2:1 — dropped into a legacy slot it gets shrunk again by
  the launcher. `mipmap-anydpi-v26` puts the mark inside the 66 dp safe zone, so
  a circle and a squircle both frame it without clipping.

The generator scales the mark per target (80% legacy/iOS/web, 56% adaptive
foreground, 68% maskable and round) because the safe zones differ; the numbers
and their reasons live in the script's docstring.

**What would change our mind:** a supplied square or 1:1 mark, which would let
every target use one framing instead of five.

---

## 11. Dashboard: hierarchy, not a card grid

The first dashboard was four equal KPI cards over four equal panels. Every
surface had the same weight, so nothing led the page and the reader had to scan
all eight to find out whether anything needed doing. The layout now has a
reading order:

1. **Revenue** - the widest surface, faintly tinted, because "how did the week
   go?" is the first question. The chart marks the current week in the accent,
   puts the average on a dashed rule and writes both the average and the best
   week underneath, so the plot is never the only way to read it.
2. **Shop ledger** - the four numbers as rows with right-aligned, tabular
   figures, the way they would appear on a stock sheet. Label and memo stay
   left; the movement sits under the value.
3. **Stock by category** - one part-to-whole ribbon instead of five progress
   bars, with the exact value and share in a one-column legend.
4. **Recent activity** - a timeline, because sales and deliveries are a
   sequence; the tab still separates the two directions.
5. **Needs restocking** - a full-width queue of tiles rather than a table, so
   five items are visible at once on a desktop.

Two constraints shaped it. Amber stays reserved for the update chip, so a
restock tile uses red for empty and a blue cover meter for low; and the meter
measures what is left, never urgency, so a longer bar cannot mean a worse
problem. The category ribbon and every ledger and restock row are separate
semantics sentences, tested in `packages/app_shared/test/dashboard_test.dart`,
because layout alone is invisible to a screen reader.

**What would change our mind:** real data with more than five categories or a
second store, where the ribbon and the queue would both need a different
comparison (stacked over time, or grouped by supplier).

---

## 12. Tenancy: a business has outlets and people, not one shop and one owner

The first schema tied a person to exactly one business by making the profile
primary key the auth user, and every business table hung directly off that
business. That was honest for a single shop and wrong the moment a customer
opens a second outlet or takes a partner: an outlet had nowhere to exist, an
owner could not be equal to another owner, and a person could never hold a
place in two businesses.

The model now separates the three things that were fused together:

- **The business** is the tenant. Outlets belong to it. The catalogue and its
  prices belong to it, because the price is the same in every shop.
- **The outlet** is a dimension on transactions, not a permission boundary.
  Staff are not assigned to a shop; they choose the outlet at the moment of
  sale, which is also the moment it matters. That choice is simpler than an
  assignment roster and matches how a counter actually works, and it keeps
  stock visible everywhere, which is what a seller needs.
- **The membership** is the person's place in a business, `(business, user)`,
  with a role of `owner` or `employee`. The profile is just the person. One
  login can therefore hold places in several businesses, and the app needs a
  business switcher because of it.

Two consequences are deliberate. Stock stays derived from the append-only
ledger and merely gains an outlet, so two people scanning at once still cannot
overwrite each other. And the transfer between outlets writes both sides in one
transaction instead of modelling goods in a van: with shops that close enough
together, an in-transit state would be a second state machine to explain to
staff, and it would be wrong the first time someone forgot to confirm receipt.

**What would change our mind:** a warehouse or a courier leg where goods
genuinely sit between two places for hours, which would need an in-transit
state and a reconciliation report.

---

## 13. Approvals are domain objects; privileged access is functions, not policies

An owner has to be able to trust a shop they are not standing in, and an
employee has to be able to do their job without waiting for a phone call. That
is a workflow, not a permission flag, so the schema records it:

- **A one-time key carries a role.** Redeeming it does not grant access; it
  opens a join request. Any owner approves, and the key is spent either way.
  Co-owners and employees use the same path, so there is one flow to explain
  and one place where a mistake can happen.
- **A product change is a request, not an edit.** Employees can add, edit or
  remove a product, but the catalogue only changes when an owner approves the
  diff. Owners' own changes apply immediately and are logged. One pending
  request per product: a newer request replaces an older pending one rather
  than stacking decisions on top of a version nobody has seen.
- **Decisions are recorded separately from facts.** Sales and stock movements
  are the facts and live in their own append-only tables. Who approved what,
  who joined, who left, which outlet was opened, is an audit event. Deriving
  the second from the first is impossible once an approval has no sales row.

The developer profile is the exception that has to be designed against itself.
A platform operator who can read every business is the most valuable account
in the system, so it is not a role, not a membership, and not a claim the
client can set. Cross-tenant access exists only as a named server-side
function that checks a platform-admin table and writes an audit row before it
returns anything. No Row Level Security policy ever widens a query across
tenants. If that account is compromised, the logs are the only thing that will
say what was read — so the logs come before the capability, not after it.

**What would change our mind:** a support team instead of one operator, which
would need scoped support roles, time-boxed access and a break-glass approval
rather than one all-or-nothing identity.

---

## 14. Margin is a fact, so the cost is copied onto the sale line

Gross margin is one of the numbers the owner will compare outlets on. Computing
it from the product's current `cost_paise` would mean that editing a cost today
silently rewrites last month's margin, and two owners looking at the same month
would see different numbers depending on when they looked.

The sale line therefore stores the unit cost at the time of sale, next to the
price it already stores. Margin is then arithmetic over rows that never change,
the same reason stock is a ledger rather than a column. The cost snapshot is
also what makes a historical comparison between outlets honest: each shop is
measured against the cost that applied when it sold.

**What would change our mind:** weighted-average costing across purchases, which
would make the snapshot a computed average at sale time rather than the product
cost.


---

## 15. A ledger is read a window at a time, and the window is its own

The stock ledger answers "what moved in the shop", so it needs a period. It
does not reuse the reports period: an owner who narrows the ledger to today
must not also narrow the outlet comparison behind it, and vice versa. Two
notifiers over the same `ReportPeriod` enum keep the control identical while
keeping the two pages independent.

The page also reads the resolution at query time rather than in the widget:
product names, outlet names and the actor come back embedded with the
movement. A product renamed later is read under its current name, and a row
never needs a second lookup. The person is the one field the database may
refuse to embed - a non-owner sees a dash, not a blank and not a guess.

**What would change our mind:** a real need to compare two periods side by
side, which would want one selected range shared by both pages.

---

## 16. A restock suggestion is the shortfall, and the draft stays on the device

The dashboard could say which products were low; buying needs a number. The
suggestion is the shortfall back to the reorder point, never less than one:
a product sitting exactly on its line still has to be ordered or it never
leaves the list. A product with no reorder point is never suggested, matching
the low-stock rule the database already uses.

The suggestion is editable because suppliers sell in pack sizes, and the edited
list is kept in `SharedPreferences` per business, not on the server. Until the
order is placed it is a note about what someone intends to buy, not a fact
about stock; storing it server-side would need a supplier and a purchase order
to mean anything. Copying is plain text, which is the one format that goes into
a WhatsApp message, an email or a note without an export step.

**What would change our mind:** suppliers and purchase orders in the system,
which would make the draft a real document with a status and an owner.

---

## 17. A receipt is the stored sale, and margin is an owner's view

The bill page and the PDF print the `total_paise` copied onto the sale row and
the `unit_price_paise` copied onto each line, never a fresh sum from today's
catalogue. A reprint therefore cannot disagree with the receipt the customer
was given, and a later price change cannot rewrite history.

The lines also carry `unit_cost_paise`, but cost and margin are shown only to an
owner. An employee ringing sales needs the total and the items; the business's
buying cost is not part of doing that job, and hiding it in the UI is honest
about who the number is for. The database still permits the read because the
same row is needed to record the sale.

A till discount is visible as an adjustment instead of being folded into the
lines. If the stored total and the line prices differ, the page says so; a
receipt that quietly looks like it adds up is worse than one that states the
discount.

**What would change our mind:** a staff role that is explicitly trusted with
margin, which would make this a permission rather than a role check. Voiding a
sale stays out of this increment because it needs a schema change and a
compensating-movement function that every report must respect.

---

## 18. An import is one transaction, and running it twice cannot double the shelf

Parsing happens on the device because the review has to be immediate and the
file can be large; writing happens in one `import_catalogue` call because a
catalogue is one decision. If any row is refused the transaction rolls back.
A half-imported shop is not a state this code can leave behind, because there
is no second call to finish the job later.

A product is matched by barcode first, the identity a supplier prints on the
box, then by name ignoring case and extra spaces. A row whose values already
match is counted and shown but never written, so re-uploading a corrected file
does not touch rows that were already right.

Opening stock is written only for a product the same call created. An existing
product that arrives with a quantity is refused and told to record a purchase.
The alternative, quietly adding the file's quantity to the real shelf, would
turn a harmless second upload into stock that exists only on paper, and the
more the import looked successful the more wrong the count would be.

Every row is checked twice: in the planner, which can point at a line and
explain it, and in SQL, which is the guarantee when the client is not ours.
The function is owner-only because importing is a catalogue-wide act.

**What would change our mind:** real supplier files that cannot be reshaped
into the template. That is when xlsx column mapping earns its complexity;
CSV covers anyone who can export from a spreadsheet, which is most shops.

---

## 19. A label is evidence of stock, not a listing in the catalogue

A label is a physical object with a cost, and printing one for a product that
was never received wastes the sheet it sits on. So the sheet is built from stock
evidence: the product must be active, its barcode must be printable ASCII, and
`product_stock.last_movement_at` must be set for the chosen outlet. That column
already exists in the view, so this rule needed no migration and cannot drift
from the ledger it is derived from. A product that has sold out still gets a
label; one that was created and forgotten does not.

Everything excluded is counted by reason. A sheet with eight labels instead of
twenty is not a bug when the page says fourteen products never moved at this
outlet and two have no barcode.

The preview is a drawing, not a second renderer. A `CustomPainter` lays out the
same three-by-eight geometry and consumes the same `barcode` package operations
as the PDF, so the two cannot disagree about bar widths. Its own text is small
because it is a picture; the readable answer is the summary above it and the
`Semantics` label that names the products.

The file is shared, not sent to a print dialog, for the reason in #17: the
browser's print preview would pull pdf.js from a CDN, and a label sheet should
not depend on a third-party script being reachable.

**What would change our mind:** shops that need two or three copies of each
label, or a specific die-cut label stock, which would turn the fixed A4 geometry
into a choice. Both are real requests and neither changes the selection rule.

---

## 20. Dead stock is measured from evidence, never from a flag

The report calls a product dead when three things are true together: it is
active, it has stock somewhere, and it has not sold inside the chosen window.
The last sale comes from `sale_items`, not from a denormalised "last sold"
column, so the number cannot drift from the receipts. A product that has never
sold has no date to compare, so its age is measured from `created_at`: stock
received last week is not a problem, stock that has sat since the catalogue was
opened is. Inactive products are excluded, because that is a catalogue question
rather than a stock one.

The window is 30, 60 or 90 days, held beside the report like the period. It is
a reading choice, not a business setting, and it does not follow the reader to
the inventory screen.

Value at cost and at list, and the category split, are computed on the device
from the catalogue and the stock view the app already reads. That is deliberate:
the inventory screen and the report cannot disagree about what is on a shelf,
and no second aggregate has to be kept in step. A negative outlet is clamped
before products are added up, matching `outlet_comparison`, so an oversold shop
does not cancel another shop's stock.

The movement summary folds the ledger into four numbers per outlet: arrived,
left, sold, damaged. Transfers and adjustments are counted as arriving or
leaving rather than given columns of their own, because a report is read for the
shape of the flow; the ledger still names every row. Damage is the only red
number on the panel, and only when it is above zero.

The category split is a list with a share printed as text, not a chart. A bar
per category would have competed with the sales line on the dashboard and would
have needed a second text equivalent for no extra answer.

**What would change our mind:** batch or expiry dates. If a business starts
tracking lots, "dead" means a batch sitting past its date, and the rule moves
from the product to the lot.

---

## 21. A price change is logged by the database, not by the form that made it

Three paths can move a price: a product form, a catalogue import, and a bulk
update. If each one wrote its own history row, a fourth path added later would
silently leave a gap. So a trigger on `products` records every real move of
`price_paise` or `cost_paise`, whoever performs the update, and only when the
value is actually distinct: saving a name must not fill the history with rows
that say nothing. The actor is `auth.uid()` at the moment of the write, which
is the only trustworthy attribution the database has.

The bulk preview and the transaction use the same formula: scale by the
percentage, then round to the chosen step with a floor of one step. What the
owner approves is what is written, down to the rupee. The guards live in the
function, not only in the form: an owner, a change between −90 % and 500 %, a
step between 1 paise and ₹1000, and one update, so a partial change cannot be
left behind.

Only percentages are offered, not a typed fixed price. A fixed price across a
whole catalogue is almost never what a shop wants: shoes and cables do not
share a number. A single product already has its own form for an exact price,
and it is logged by the same trigger.

The history is read a period at a time, capped at 300 rows, rather than
downloaded whole. It groups by day in the client because the query already
ordered it; grouping only adds headings. An employee sees the history and the
dash where another person's name is hidden, exactly as the stock ledger does;
only an owner gets the bulk panel.

**What would change our mind:** scheduled changes, where the trigger would also
need a future `effective_at` and sales would have to respect it, or per-outlet
pricing, where a price would stop being one number on the product.

---

## 22. A product carries its pricing method, and the catalogue stores computed money

Pricing is configured per product, not as one global rule. A product chooses
**Margin** or **Discount** and stores only the fields for that method:

- **Margin:** MRP, GST %, Margin %. Selling price is
  `MRP × (1 + Margin% / 100) × (1 + GST% / 100)`. The purchase cost remains the
  shopkeeper's own editable figure.
- **Discount:** MRP, GST %, Selling discount %, Purchasing discount %.
  Selling price is
  `MRP × (1 - Selling discount% / 100) × (1 + GST% / 100)`; purchase cost is
  `MRP × (1 - Purchasing discount% / 100) × (1 + GST% / 100)`.
- GST defaults to 18 % for new products; margin is zero or more; GST and both
  discounts stay between 0 and 100. Each product can edit its percentages later.

The `products` row keeps `price_paise` and `cost_paise` as calculated values so
sales, receipts, reports, stock valuation, labels, restock and price history do
not need a second pricing path. The one arithmetic lives in
`packages/core/lib/src/tenancy/product_pricing.dart` and in the two
`pricing_*_price_paise` SQL helpers; the form preview, saving, imports, employee
approval and bulk price change all use it. Bulk price changes now scale MRP and
recalculate both figures, and a catalogue import with the old `cost`/`price`
columns maps them to Margin at 0 % margin/GST (preserving its numbers) while
accepting optional pricing columns.

Existing products were migrated in `20261221120000_product_pricing.sql` to
Margin with MRP equal to their old selling price, 0 % margin and 0 % GST, so
their selling price and purchase cost did not move. The checks on the row reject
a product carrying both a margin and discount fields.

**What would change our mind:** tax-inclusive MRP or input-credit accounting,
which would separate GST from the selling and purchase cost figures; or a need
to keep a manual selling price alongside the formula.

---

## 23. Sale actions share one basket, and every feature belongs to one priority box

The app's core job is recording a sale, so every new feature is classified into
one of four boxes in `docs/WORKFLOW.md` before work starts: **Sell now** (high
priority, urgent), **Run the shop** (high priority, not urgent), **Quick
interruptions** (low priority, urgent) and **Later** (low priority, not urgent).
The box decides both build order and where the control lives: box 1 in the
shell or home's direct sell path, box 2 in a tab or detail page, box 3 as a
transient affordance, box 4 in the backlog.

The sale basket lives once in `saleBasketProvider` (with the chosen outlet in
`selectedSaleOutletProvider`) instead of inside the Sales screen. Scanning,
home-page search, a product page and the till's picker are different doors into
the same sale, so moving between them cannot lose a line or price the shelf
from a different outlet. A product page shows Add to cart until its line
exists, then minus and plus around the shared quantity; the shelf count is the
ceiling and zero at the chosen outlet refuses the add.

**What would change our mind:** multiple simultaneous sales held side by side
(which would make the basket a list of named carts), or a checkout flow that
needs its own persistent draft server-side before payment.

---

## 24. Search takes over the page, and the bill follows the sale

Two Box 1 patterns keep the counter fast. Typing in the home search replaces
the content below the bar rather than pushing the dashboard down, so results
appear where the eye already is; each result's right-hand control is Add to
cart, and adding leaves the query in place so the next product can be found
without going back. A cart button in the top bar shows the live basket count
from the same `saleBasketProvider` and opens Sales.

Recording a sale now returns its id and opens that sale's bill immediately;
Back names Sales. The bill's Receipt action still builds the stored-sale PDF,
now laid out as a cash-receipt slip (centred uppercase shop heading, star
rules, Description/Price rows, bold total, reference rows, thank-you and a
Code 128 barcode). All text inputs share a 24 px line box between equal 12 px
vertical paddings so single-line controls stay 48 px with the glyph centred.

**What would change our mind:** a multi-line receipt design with tendered cash
and change fields once the till records those; today the PDF only prints the
payment method and facts the sale actually stored.

---

## 25. The basket is a floating chip and checkout is its own page

The Sales page is for finding the next product and reviewing previous sales, so
it holds the shared search bar and the recent-sales list with period, outlet and
sort filters — not a basket panel that disappears while searching or a
thousand-row catalogue. Checkout moves to `/sales/cart`: the selling outlet,
basket lines, quantities and Record sale.

A floating cart chip sits over the app frame whenever the basket has items, the
way a food-ordering app keeps the cart one tap away from any screen. It shows
the live item count and total, opens the cart page and offers an X dismissal;
because dismissal stores the exact basket snapshot, any later change restores
the chip. Top-bar cart, bottom-bar Scan and the chip all lead to the same cart.

**What would change our mind:** a checkout that needs a multi-step flow
(payment method, Udhar ledger, customer details), which would make the cart a
stepped page instead of one panel.

---

## 26. One minimal launch screen, and one motion vocabulary

The launch state is now the same on every surface: warm paper, one centered
GStock brand mark and, once Flutter owns the screen, a short status line. The
old splash drew a rule across the brand, staggered its children and stacked a
label underneath; that read as decoration performing before the shop opened.
`SplashScreen` now fades only the whole lockup once over 260 ms, and under
reduced motion it is drawn immediately. The web shell shows the same static
lockup in `index.html` and removes it on `flutter-first-frame`; Android uses the
same paper and mark for both the pre-12 launch drawable and Android 12's system
splash, and the web manifest background matches the paper.

The motion audit restored the three documented timings in `Motion`: 100 ms
feedback, 180 ms state changes and 260 ms entrances. Page reveals run as one
260 ms settle per page rather than a long section-by-section stagger. Dialogs,
toasts, popovers, tooltips, switches and checkboxes now go through shared
helpers or pass `Motion` durations, so they honor reduced motion instead of
keeping shadcn's default 150-200 ms animations. The chart and pull-to-refresh
controls also settle immediately if reduced motion is switched on mid-animation.

**What would change our mind:** a documented interaction that needs a fourth
duration, or a launch surface that needs to communicate progress rather than
brand while the app boots.

---

## 27. The cart strip spans the width and confirms removal in place

The floating cart chip is now a bottom strip, not a compact pill: it fills the
available phone width between the page gutters (capped on desktop like the rest
of the app) and keeps the reference's three zones - sale summary, primary View
cart action and X. The summary reads "In cart" with the live item count and
total; both the summary and the filled View cart button open `/cart`.

Tapping X no longer hides the strip immediately. The strip slides left in place
and reveals a destructive Remove action in the same chip; tapping X again
cancels, changing the basket resets it, and confirming Remove clears the sale
basket. The strip sits above the phone tab bar (never over it), clears itself
after three seconds on its own, and returns whenever the basket changes; the
sale stays alive after the strip steps aside, so checking out does not depend
on dismissing it. Motion uses the shared 180 ms standard transition and
collapses to an instant swap under reduced motion.

The strip also follows the on-screen keyboard. The app frame does not resize
for the IME, so while `MediaQuery.viewInsets` reports a keyboard the phone tab
bar steps aside and the strip sits 12 px above the keyboard; when the keyboard
closes the tab bar returns and the strip settles back above it. This keeps the
strip reachable while the person is still typing in search or a form.

**What would change our mind:** a sale that needs the strip permanently visible
instead of returning on each basket change.

---

## 28. One Cart page, one Manage page and a full Account page

The tab bar and rail now carry only Dashboard, Inventory, Reports and (for an
owner) Manage. Sales is not a page or destination: `/cart` is the single
sell-and-checkout page, with the same `ProductSearch` convenience as the home
page above the outlet and basket so another product can be added without
leaving the cart. Old `/sales` and `/sales/cart` links redirect to `/cart`;
the full sales history stays under `/sales/history` and is reached from Reports.

Manage merges the old Team and Outlets screens into one owner-only page:
approval queues, people, keys, outlets with their add/edit/transfer actions, and
the business closing footer. Pending joins and catalogue changes show as the
same count pill used by the cart on the Manage icon in the rail and phone tab
bar; the top-bar bell is gone. `/team` and `/outlets` redirect to `/manage`.

The top-right account button - and the rail's account row - opens `/account` as
a full page instead of a dialog. It holds linked accounts and switching, add
account, business switching, sign out, the Appearance choice (Light/Dark moved
from the top bar), and the update card when the updater is available. Onboarding
and the developer console push the same page over the app. The top bar now
carries only the page title, cart and account controls.

**What would change our mind:** a sale path that needs to remain open beside the
cart while browsing a catalogue page (which would justify a separate Sales list
again), or enough daily staff/outlet actions that Manage needs its own internal
tabs.

---

## 29. The Cart page drops redundant chrome and borrows the shared stepper

The Cart page used a `PageScaffold` leading action, which drew a Back button,
a blue rule and an extra gap under the app bar even though the app bar already
named the page and platform/browser Back works from any route. The page now
starts with the product search (and, when editing quantities, the shared
`SaleQuantityStepper`), reclaiming that whole row.

Basket lines no longer carry a bare 76 px text input for quantity. They reuse
`SaleQuantityStepper` exactly as the home search and product page do: minus,
live quantity and plus, with plus disabled once the line reaches the chosen
outlet's shelf limit. The line keeps its X remove control. With no other panel
sharing the basket, its `AppPanel` card was pure chrome, so the basket now sits
directly on the paper: an eyebrow heading with the item count, hairline row
separators, the total and the full-width Record sale button.

**What would change our mind:** a Cart page that gains additional panels
(payment details, Udhar customer selection), where grouping the basket into a
surface would help separate it from the new sections.

---

## 30. Phones get no Back row, filters stop looking like buttons, and patches need only a restart

`PageScaffold` used to repeat a Back control and a rule on every phone page,
even though the top bar names the page and Android's back gesture already
returns. Below 900 px it now drops `leading`, the hairline and the blue mark;
the page starts with its own content. `_BackScope` on each page route keeps the
opener hint with the page for the system gesture, so a product opened from
dashboard search still returns to the dashboard rather than Inventory.

Page actions and filters are now separate grammars. True actions stay in the
shared action row (compact icon targets on a phone, labelled buttons on a desk).
Period, outlet, direction and other filters moved out of `actions` into a
`PageScaffold.filters` slot and use `ChoiceChips` as quiet text tabs with a blue
underline rather than outlined/secondary buttons. Outlet pickers, transfer
targets, pricing choices and the developer console switches use the same tab
control. `StatTile` dropped its `AppSurface` box and heavy padding while keeping
the eyebrow, large figure, memo and lead/red rule, so Dashboard, Reports and
Manage show their numbers directly on the paper instead of inside cards.

Android updates now prefer Tier 1 Dart patches. The update controller asks
Shorebird through `shorebird_code_push` before offering a full APK: a patch
shows "Download update", stages through the updater and then asks for
"Restart app"; the process closes cleanly and the next cold start runs the new
Dart code, with no Android installer and no reinstall. Only a newer `latest.json`
`versionCode` (native code, permissions, plugins or engine) still uses the APK
flow, ahead of any patch because a patch cannot carry native changes. Merging
Dart/UI work to `main` now runs **Patch Android** automatically against the
release in `apps/mobile/pubspec.yaml`, skipping `Release ` commits whose base APK
is still being built. The installed releases keep Shorebird's automatic
background check, so the patch downloads on one launch and applies on the next
cold start; the update card also reads the patch state through
`shorebird_code_push`, offering Download update and then Restart app when an
older release has no automatic check. `shorebird.yaml` ignores the generated
`NOTICES.Z` asset diff so adding a Dart package does not block a code patch;
real asset changes still need a full release.

**What would change our mind:** a phone needing a single tap that both downloads
and reopens the app (which needs a native restart call in a new release), or a
native release flow that can avoid Android's installer entirely on normal
sideloaded phones.

---

## 31. Toasts clear themselves above the phone navigation

A phone toast sat at the bottom of the window over the tab bar and, because
its enter and leave effects had different total durations, `ShadToaster`'s hide
future was cancelled when it rebuilt. The toast became transparent but stayed in
the tree at the bottom of the screen, blocking taps on the navigation bar until
the app restarted. Enter and leave now share one duration, so the toast is
actually removed after three seconds for a confirmation (a refusal stays
longer). It is positioned above the tab bar and above the keyboard, and has no
close control: it clears on its own without manual dismissal.

**What would change our mind:** an error that needs an explicit acknowledgement
rather than a timed read.

---

## 32. Page changes hand over through the paper

Switching tabs and opening a page used to cross-fade the incoming route straight
over the outgoing one, so for a moment both pages drew on top of each other and
the old content bled through the new. `appPageTransition` now hands over through
the paper: the old page fades out in the first 45 % of the 180 ms transition and
the new page fades and lifts in during the rest, so the two never share a
visible frame. Tabs keep their small 0.8 % travel and pages the 2 % lift; reduced
motion still swaps them immediately with no transition.

**What would change our mind:** a navigation metaphor that deliberately wants
both pages side by side, such as a split view.

---

## 33. The dashboard leads with sales and keeps only four modules

The dashboard is now four decisions at a glance: **Total sales** (a giant figure
with a Today / Week / Month dropdown), **Current stock value**, a **Revenue**
chart with its own Today / Week / Month segmented filter, and **Sales activity**
(who sold what, where, when and for how much). The old operational dashboard -
stock-at-list hero, approvals queue, outlet table, restock list, employee
"Your sales" panel and generic activity feed - is gone. Approvals stay on
Manage and the restock planner is opened from Reports, so no workflow lost its
entry point. Product search remains above the four modules because ringing up
a sale is the one action a shop does from home; searching still takes over the
page below it.

`dashboardProvider` loads Today, Week and Month summaries and series together,
plus the eight most recent sales, so the two independent period controls switch
instantly with no extra round trip. `ReportPeriod` is the shared period type,
with a compact `shortLabel` for pills and dropdown rows.

The shared design language moved with it. `ChoiceChips` is a segmented pill
track (quiet warm track, one filled blue pill for the current choice) instead of
underlined text tabs; `StatTile` is a raised metric card with a short tone rule,
quiet label, figure and memo instead of floating text; the revenue chart is a
smooth blue line over a soft area with a faint grid, a blue selected-point
value card, and tap, drag or hover selection with one written semantic summary.
Sales activity rows carry an initials monogram and open that sale's bill, with
Back returning to the dashboard.

The new `sales_series` and `recent_sales` RPCs are `SECURITY DEFINER`: they
assert business membership once and apply the same visibility rule as the sale
tables - an owner sees every recent sale, an employee sees only their own - so
an employee can read business totals without being able to enumerate
colleagues' bills. Amounts stay integer paise; series buckets are generated in
SQL so empty hours and days still appear on the chart.

**What would change our mind:** a dashboard that needs an operational alert
(such as pending approvals) surfaced before leaving for Manage, or sales
activity becoming a full list that deserves its own routed page.

---

## 34. The dashboard sits directly on the paper, and cart removal waits for confirmation

The dashboard's four modules are no longer wrapped in white cards. The reference
we are following separates content with whitespace, scale and small tone rules,
not bordered boxes; our warm paper already supplies the quiet layer, so each
card only added an inset, a second near-identical neutral and a border around
the same content. Total sales, current stock value, revenue and sales activity
now sit directly on the paper, aligned to the page edge. On a wide screen the
two top sections share a row and the chart shares a row with activity, with
generous gaps; on a phone they stack with whitespace. The only surfaces left
are controls (search, period pill, segmented track, dropdown menu), the small
stock icon chip and the chart tooltip. `StatTile` is flat again for the same
reason, so Reports and Manage match the dashboard.

The cart strip's three-second auto-hide timer now pauses while the reader is in
the Remove confirmation. Tapping the X never clears or dismisses the strip: it
slides the summary left to reveal the red Remove action, keeps the strip on
screen for as long as that choice is open, and X again cancels back to the
normal strip. Only pressing Remove clears the sale and hides the strip. Without
pausing the timer the strip could disappear a moment after X was tapped, which
read as the X deleting the cart.

**What would change our mind:** a dashboard section that needs to be visually
grouped with a different background (for example an embedded form or a
different entity), or a cart flow that needs removal confirmed in a separate
dialog rather than in place.

---

## 35. Dashboard stats are centred and the chart tooltip waits for the pointer

The two headline metrics - total sales and current stock value - centre their
figures and supporting line inside their sections, following the reference's
centred analytical numbers; the section label and period/icon cues stay at the
edges so the numbers read as the focus.

The revenue chart no longer keeps the latest point selected at rest. The line,
area and axis sit clean until the plot is hovered with a pointer, or tapped and
dragged on a touch screen; only then does the blue value tooltip and point
marker appear. Moving the pointer away or tapping outside the plot clears the
selection. The written semantic summary remains at all times for screen
readers.

**What would change our mind:** a dashboard where the latest value must be
readable without interacting with the chart, which would justify a static
annotation instead of a hover card.

---

## 36. Centred stats stay phone-only, and the segmented pill is slimmer without a hover blink

Centring the two headline figures works on a phone, where each section owns the
full column width. On a wide screen the sales and stock sections share a row, so
their labels, figures and supporting lines align left to the section edge; only
narrow layouts centre them.

`ChoiceChips` was visually oversized: a 48 px pill plus padding drew a 54 px
track. The visual track is now 40 px with a 38 px pill and slightly smaller
label, while each option keeps an invisible 48 px touch target; large text lets
the track grow again. The loose inline dashboard period control also narrowed
from 300 px to 260 px.

The unchosen pill's hover fade used to start from `hidden(primary)` and end on
paper at 72 % alpha. Because those two colours have different RGB channels, the
100 ms fade passed through a dark blue-grey frame on first hover - the old
"hover blink". Rest now starts from `hidden(background)`, the same paper hue it
fades to, so the hover only changes alpha. A test locks the rest colour to that
hue.

**What would change our mind:** a phone layout that gives the figures a wider
row of their own where left alignment reads better, or a segmented control that
needs a larger pill to carry longer labels.

---

## 37. Reports puts its actions and period on one desk row, and loose chips stay compact

The shared segmented control was sizing each option to the maximum bounded
width whenever it sat in a loose parent such as a `Wrap`, so the Reports period
filter stacked three full-width bars down the web page. Each option now sizes
to its own label unless a tight parent stretches it across a track; the 40 px
track and 38 px pill stay compact in a row.

Reports opts into `PageScaffold.inlineFilters`: on a desk its three action
buttons start at the left edge and the Today / Week / Month period control
closes the same row on the right, just above the hairline. Phones keep the
compact action row and the full-width period strip stacked. The Reports periods
use the short `Today`, `Week`, `Month` labels so they read like the dashboard
control.

**What would change our mind:** a page with several multi-option filter groups
(such as the stock ledger) needs its own full-width filter row rather than
sharing the action row.

---

## 38. Toasts can be swiped away in either direction

Every app toast now responds to a horizontal drag. The surface tracks the
finger one-for-one; releasing past 35 % of its width or with a sideways fling
over 650 px/s carries it out in that direction with an ease-out travel of
260 ms, fading only in the final part of the trip. A shorter, slower drag
settles back to rest with the shared emphasized curve. Under reduced motion the
toast leaves at once without a travel animation.

The surface owns the idle timer (3 s for confirmations, 7 s for refusals) so a
touch or drag can pause it and a failed swipe restarts the full window; the
toaster's own timer is parked out of the way. Swiping never plays the toaster's
default fade as well - the surface finishes its own exit and then clears the
toast without a second animation. Only the cleared cart/toast covering issue
from earlier remains the reason its layout slot is removed synchronously once
the trip ends.

**What would change our mind:** a toast with an action button that needs its own
tap target, in which case the drag would start only from the toast's non-action
area.

---

## 39. The cart strip stays while the cart has items, and the cart survives a restart

The cart strip no longer runs a three-second auto-hide timer. While any line in
the basket has a positive quantity the strip stays visible over the page, and
only clearing the cart (or opening the Cart page, which shows the same sale)
removes it. Tapping elsewhere does nothing to it; X still opens the Remove
confirmation and Remove clears the sale.

The basket is now saved on the device through `SharedPreferences`, scoped by
business and signed-in account, so one person's/account's draft cannot appear
for another on the same device. Each line stores the product snapshot the
counter has read out (id, name, unit, price, cost, active/category fields) and
its quantity; on launch the provider restores the saved lines asynchronously
and ignores malformed or missing storage instead of blocking the till. Every
add, increment, decrement, remove and clear writes the new basket (or deletes
the key when empty). The restore is generation-guarded so a late read cannot
overwrite a basket the user has already started changing, and business or
account switches reload the matching saved cart.

**What would change our mind:** a shared multi-device counter that needs the
draft synced through the server, or a policy that requires sign-out to discard
the pending sale on a device.

---

## 40. A sale can be cancelled from its bill, restoring stock and logging the cancellation

A sale is never deleted. Its bill gains a destructive **Cancel sale** action
(hidden once the sale is already cancelled) which asks for confirmation, then
calls `cancel_sale`. The database marks `sales.cancelled_at` / `cancelled_by`,
writes a positive `return` stock movement for every sale line at its stored
cost with the note "Sale cancelled", and writes a `sale.cancelled` audit event.
Only an owner or the seller of that sale can cancel it, and a second request is
refused. The stock ledger therefore stays append-only: the original sale and
its reversal both remain as history.

The cancelled bill stays in the bill history, clearly marked **Cancelled**, and
its detail page shows a red Status entry with the cancellation time and a note
that stock returned to the shelf. A reprint of a cancelled sale carries
`CANCELLED` in its title and status, so an old receipt cannot pass as live.

Every sales report excludes cancelled sales (`business_summary`,
`my_sales_summary`, `sales_trend`, `outlet_comparison`, `outlet_top_items`,
`sales_series`, `product_last_sale`), while stock values include the returned
movements. `recent_sales` now returns both the original sale event and a
cancellation event at its own time with its own actor, so the dashboard's Sales
activity logs "who cancelled the sale of what" and opens the cancelled bill;
employees still only see their own sales and the cancellations on them.

**What would change our mind:** a partial return/refund flow where only some
lines come back, or a shop policy requiring an owner's approval on every
employee cancellation.

---

## 41. Dashboard headers follow the phone alignment, and Revenue reads on one line

On a phone the two headline sections now centre their small titles along with
their figures: "Total sales" (with its blue rule) and "Current stock value"
(with its grey rule) sit centred over the hero numbers, while wide screens keep
them left-aligned with the figures. The stock section no longer carries the
pale icon chip at its top right; the label and memo carry it without a
decorative tile. The total-sales period pill trims its right padding so the
chevron sits with the same visual margin as the word on the left, and its
height matches the shared segmented pill.

Under Revenue the title stays left and the total (`₹… · N sales`) moves onto the
same row at the right edge instead of sitting as a subheading; only large text
stacks the total under the title. The Today / Week / Month controls throughout
the app stay on the single shared `ChoiceChips` control, so every page draws
the same 38 px pill in a 40 px track with a 48 px target.

**What would change our mind:** a phone layout that needs the section title and
period selector stacked to make room for a very large period label.

---

## 42. Decorative rules give way to type and spacing

The short 24x3 rules that led section and metric labels read as a repeated
template ornament, so they are gone. Dashboard titles, onboarding's eyebrow
and the sign-in cover now stand on their own typography and spacing;
`StatTile` and `MetricFigure` carry lead and alert tones in their label type
(blue and heavier for the lead, red for an alert, with the value and memo also
red) instead of drawing a coloured rule above themselves. `RuleReveal` is
deleted, and `PageScaffold` keeps only its full-width desk hairline without the
overlaid 64 px blue mark. The toast drops its 3 px tone stripe; the leading icon,
surface and wording still carry the tone.

Functional marks stay: the revenue-share bar, loading trace, active navigation
indicators, chart gridlines, structural dividers and text placeholders. The
point is to keep geometry for data and state, not for decoration. Earlier
entries that described short tone rules or blue marks (30, 33-35 and 41) are
superseded on that point.

**What would change our mind:** a dense screen where labels alone fail to
separate groups at a glance in usability testing, or a redesign that gives
lead/alert a stronger non-colour cue such as a text status word.

---

## 43. A full design-audit pass raises the floor across every screen

Three design references (Impeccable, the Vercel Web Interface Guidelines and the
Claude Design Auditor) were studied and audited against the app. Their shared
rules are now written down in `docs/DESIGN_GUIDELINES.md`, and the concrete
defects found in that pass are fixed at the shared-widget level:

- **Trust and contrast.** Error toasts use `destructiveForeground` for their
  icon and full-opacity foreground on the destructive fill; dark-mode link text
  uses `theme.link`; chart tooltips keep full-opacity meta text; read failures
  map through `readFailureMessage` instead of printing raw exceptions; Product
  Search has a real `Try again` control on web; disabled selected `ChoiceChips`
  stay readable; all user-facing progress labels end in `…` and never read as
  questions.
- **Forms and recovery.** Every field has a persistent visible label, each
  control exposes one accessible name, AppField stops duplicating labels for
  screen readers, sign-in validates inline and focuses the first invalid field
  with a real busy label, input dialogs ignore scrim/back dismissal, and product
  and stock forms confirm before discarding typed work — including system back
  through the shared `LeaveGuard`.
- **Responsive and 200 % text.** Cart lines, price preview/history rows, data
  tables and metric ledgers restack instead of ellipsizing; cart chip and
  bottom-bar labels stop shrinking back down with `FittedBox`; CountBadge grows
  with text; the cart strip reports its real height to `PageScaffold` so it
  never covers the last action; cart and business-switcher rows show keyboard
  focus rings; routed pages set the document title and theme-colour.
- **Data integrity and empty states.** Manage, Restock, Inventory and Product
  detail show loading/error states instead of false zeros or `Delete business`
  before the team loads; Manage actions guard double-submits with pending
  feedback; key buttons name the action and copy gives feedback; restock
  steppers and inventory search have accessible names; inventory and ledger
  empty states offer next actions.
- **Platform.** Flutter Web enables and retains its semantics tree at startup;
  `index.html` and the manifest declare English and the paper theme colour;
  dark mode persists locally and updates Android system bars, web
  theme-colour/color-scheme and page background through shared platform chrome.

**What would change our mind:** a future localization pass for a second locale
or RTL layout, virtualizing inventory/search lists for catalogues beyond a few
dozen rows, syncing filters into URL query parameters, and role-gated Report
empty-state actions. Those are larger product decisions held for a later batch.

---

## 44. Sales activity rows read as compact ledger lines

The dashboard's Sales activity feed is now read as a compact ledger rather
than a repeated sentence: the initials avatar stays as the only visual clue to
who acted, the activity label (`Sold item`, `Cancelled sale`) and product
name(s) lead the row, and the amount is the emphasised figure on the right.
The date, time, outlet and item count sit in one quiet meta line, with a seller
note when a different actor cancelled someone else's sale. Status is written
as `Paid` or `Cancelled`; only a cancelled amount is muted and struck through,
and red is never the only signal.

Two marks went away. The trailing chevron is gone because the whole row is the
tap target and the icon implied a drill-down hierarchy the feed does not have.
The repeated full actor name is gone from the visible row for the same reason -
the monogram is enough at a glance - but the full name stays in the row's
`Semantics` label and tooltip, so screen readers and hover still say who
acted. Each row keeps its own hover/focus surface with a clear vertical gap so
surfaces never touch, and the 48 px target, focus ring and large-text stacking
of the amount remain. At 200 % text the meta line wraps and nothing ellipsizes
or clips.

The activity label and its semantics are selected through an exhaustive
`switch` over the activity kind. Sales and cancellations are the first kinds;
future sales, stock, billing or finance kinds extend that switch rather than
adding a second row widget, and the compiler points at every branch to update.

**What would change our mind:** a feed where the actor's name is the primary
thing an owner scans for (for example a team accountability view), which would
justify showing it in the visible row; or activity kinds that need an inline
action instead of opening a record, which would bring a trailing affordance
back.

---

## 45. Bills get daily numbers, status, customer and a scan target

Every sale now gets an immutable human bill number: `DDMMYY` plus a per-business
daily sequence padded to three or more digits (`261226001`), generated in the
business timezone by a trigger so direct inserts, old clients and new RPCs all
receive one. Existing sales are backfilled deterministically from `sold_at` and
`id`; cancelled sales keep their numbers. The printed Code 128 barcode encodes
`GSB<bill_no>` so it cannot collide with product barcodes; scanning it in the app
central scan, a shell listener or Sales history lookup opens `/sales/bill/:saleId`
under existing RLS visibility, while old short-id receipts remain display/lookup
fallbacks. Receipts and the Bill page now separate merchant/outlet identity,
bill number, status (Paid / Pending / Partially paid / Cancelled), customer,
items with quantity × price, adding-up totals, payment/due summary, barcode block
and owner-only profit. `Title`-free receipt PDFs no longer print a false CASH
title when payment is unknown, and no cost/margin ever reaches the PDF.

**What would change our mind:** more than 999 sales in a day would widen the
sequence naturally (it already allows 4+ digits); a future external-customer QR
or printable thermal layout would add a separate format without changing the
stored number.

---

## 46. Customer udhaar is a derived ledger, not a stored balance

Checkout keeps Paid/Vdhaar in the Cart: Paid requires a Cash/UPI/Card method,
while Udhaar requires a customer (search/quick-add) and allows an optional
deposit. `record_sale` writes the sale, stock deduction, a signed
`customer_ledger` charge and optional deposit payment in one transaction;
`record_customer_payment` locks the customer, accepts bill-specific or FIFO
allocation, rejects overpayment and records a payment header plus ledger rows.
Balances are derived by `sale_balances` / `customer_balances` views: cancelled
overrides everything, legacy/unlinked paid sales count as paid, and credit sales
are Pending, Partially paid or Paid from their ledger. Employees can collect
payments and see scoped khata data without direct access to ledger rows; owner
controls cancel/reversal edge cases. A partly paid credit bill cannot be
cancelled until its payment is adjusted, preventing the customer's money from
silently disappearing. Sales activity, Bill and history show customer, bill no.,
status and due amount; Finance has an Udhaar ledger with collect-payment dialog.

**What would change our mind:** customer advances/overpayment credit, payment
reversals, waivers or refund-and-cancel flows need an explicit owner workflow and
ledger allocation UX before they can be enabled beyond the current blocking rule.

---

## 47. Supplier credit is a purchase bill with owner-settled payments

Stock added via Add stock -> Bought can name a supplier (search or inline
create) and record a supplier bill: invoice no., unit cost, paid now /
partly paid / on credit, method and optional due date. The backend creates one
purchase header, outlet-aware purchase lines linked to the purchase stock
movements, and optional initial supplier payment; catalogue cost is not silently
overwritten. `purchase_balances` / `supplier_balances` derive status
(`Pending`, `Partially paid`, `Paid`, `Voided`), balance and aging. Owners can
record full/partial supplier payments and void payments/purchases (with stock
availability checks) from Finance -> To pay; employees may receive stock and
create suppliers but cannot settle existing bills or void. Purchases are
liabilities/inventory, never operating expenses; COGS still hits on sale. Multi-
line supplier delivery entry remains a follow-up; the single-product Add stock
flow covers the first vendor-credit slice.

**What would change our mind:** shops regularly receiving large invoices need a
multi-line Receive delivery document and purchase returns/credit notes; those
should be added as their own documents rather than overloading stock movements.

---

## 48. Expenses live in Finance and reduce net profit after gross margin

Finance is the money workspace under Reports: owner Overview shows Sales, Profit
on sales, Expenses, Net profit, Customers owe you and You owe suppliers; tabs
provide Udhaar, To pay and Expenses. Shop-paid expenses are recorded immediately;
employee-submitted expenses wait as Pending until an owner approves or rejects.
Owner can void approved expenses; drafts/validation/leave guard/busy copy follow
the shared form patterns. Expense categories use plain shop words; stock
purchases are explicitly excluded and link back to Add stock. Reports keeps its
six-tile summary and outlet comparison but gains a Finance action and money-owed
summary; Dashboard keeps its four modules with only quiet supporting money links.
Net profit = gross profit minus approved expenses in the period; rejected,
pending and voided rows are excluded, and supplier payments/stock purchases are
never counted as expenses.

**What would change our mind:** receipt photo attachments, recurring expenses,
reimbursement pay-out tracking, expense categories administration and multi-line
supplier invoices are natural Phase 2 additions once the ledger is trusted.

---

## 49. Cash sales celebrate once; product language stays adult

A completed Paid + Cash sale triggers the shared `showSaleConfetti` overlay once
after success: brand blue/neutral pieces, no red or amber, pointer-transparent,
semantics-excluded, auto-removed, and skipped under reduced motion. UPI/Card/
Udhaar never trigger it. Product research warns against childish gamification
for 45+ shopkeepers, so this stays a brief one-off celebration requested for
cash sales rather than a broader badge/streak system. Product decisions now
follow `docs/PRODUCT_THINKING.md` and `docs/USER_RESEARCH.md`: evidence before
spec, explicit Won't-haves, low-literacy/plain-label rules, price/unit/stock in
search results, multi-word search, visible text labels at 200% text and adult,
calm copy.

**What would change our mind:** if user testing finds the confetti distracting
or undermines trust, make it a setting or remove it without affecting the
celebratory toast.

---

## 50. Money is the top-level shop money destination

The old Reports tab is now **Money** at `/finance`, with its own rail/bottom-bar
slot and wallet icon. Reports remains its own page at `/reports`, opened from
Money's `Reports` tab and carrying a `Money` Back control; it is no longer a
tab root, and old `/reports` links still resolve there under Money. Owners see
`Overview`, `Customers`, `Suppliers`, `Expenses` and `Reports` inside Money.
Employees keep `My expenses` and `Reports` only, so owner-only khatas and
supplier bills cannot become dead links; owner finance links on Dashboard and
Reports stay hidden from employees.

The Money overview is explicitly the money home: a labelled `Quick actions`
panel adds an expense, customer or supplier directly and links to
`Customers & udhaar`, `Suppliers to pay` and `Reports`. Customers (`UdhaarTab`)
has a visible `Add customer` action at the top and in its empty state using the
shared quick-add dialog; Suppliers (`PayablesTab`) keeps `Add supplier` and
adds `Add stock on credit`, which opens Inventory and explains the
`Open a product -> Stock -> Add stock -> Bought` path for recording a supplier
bill. Expenses keeps `Add expense` as a filled primary action with an icon and
visible label at every width. Dashboard's quiet money lines now read
`Customers owe you ₹X · Open` and `You owe suppliers ₹Y · Open`; Manage adds an
owner-only helper row to the two Money lists.

On phones, page actions no longer collapse to icon-only controls: every
`PageAction` keeps an icon plus its visible word in a wrapping `Wrap` row of
48 px-minimum buttons that grow with 200 % text. This applies to Reports'
actions, Inventory (`Import`, `Labels`, `Prices`, `Stock ledger`,
`Add product`), product detail actions and every other shared page action.

**What would change our mind:** if counter testing shows shopkeepers still look
for customers/suppliers under Manage or a separate People destination, promote
those lists or add a direct Manage shortcut; if a multi-line supplier delivery
form ships, `Add stock on credit` can open that form instead of Inventory.
