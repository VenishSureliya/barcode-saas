# Priority workflow: the four boxes

GStock exists to do one job well: **record a sale before the customer walks away**.
Every feature, bug fix and design decision is classified into one of four boxes
before work starts. The box decides **when** it gets built and **where** it lives
in the interface.

The two questions are:

- **Priority:** does this protect or improve recording a sale and keeping stock
  truthful?
- **Urgency:** does someone need it right now, in front of a customer, or can it
  wait for a quieter moment?

| | **Urgent** — the counter is waiting | **Not urgent** — do it between customers |
|---|---|---|
| **High priority** — the shop depends on it | **1. Sell now** | **2. Run the shop** |
| **Low priority** — nice to have, not the core job | **3. Quick interruptions** | **4. Later** |

## 1. High priority + Urgent — "Sell now"

The sale is happening now. Anything here must be reachable in one tap from the
main chrome, never buried behind settings, and must never lose the basket.

- **Scan a barcode** - centre button in the phone tab bar; the code lands in
  the sale basket and the Cart page opens ready to record.
- **Search a product from the home page** - the search bar at the top of the
  dashboard takes over the page below it while typing (the dashboard content is
  not pushed down); each result adds straight to the cart or opens the product
  page, and the query stays ready for the next product.
- **The cart is always one tap away** - a cart button in the top bar shows the
  live item count and opens the Cart page, which carries the same product search
  as the home page so more items can be added without leaving checkout.
- **No separate Sales tab** - Cart is the single sell-and-checkout page, reached
  from the top-bar cart, the floating strip, Scan and product pages; sales
  history lives under Reports.
- **The floating cart strip confirms in place** - a full-width strip on the
  phone shows the sale summary, View cart and X; tapping X slides the strip to
  reveal Remove in the same chip, confirming clears the current sale, and the
  strip lifts above an open keyboard.
- **Add to cart from the product page** — one tap adds the product to the same
  shared sale, with minus and plus to step the quantity without leaving the page.
- **Basket** — choose the outlet, adjust quantities, see the shelf limit and
  record the sale.
- **Record the sale, then generate the bill** — Record sale opens the bill page
  directly; its Receipt action builds the PDF cash receipt and shares or saves
  it. No hunting through sales history after a sale.
- **Recover from a blocked scan** — an unknown barcode offers "Add it", and a
  product with no stock at the chosen outlet is refused before it reaches the
  basket.

**UX rule:** no more than one tap from any main screen; every sell path writes
the same basket; the home page opens with the way to sell, not a wall of
settings.

## 2. High priority + Not urgent — "Run the shop"

Important work that keeps the sale path accurate tomorrow, but does not need a
modal in the middle of a sale.

- Catalogue and pricing setup (product form, Margin/Discount pricing, bulk
  price updates and price history).
- Stock receiving, adjustments, transfers, counts and the stock ledger.
- **Manage is one page.** Team, people, keys, approval queues and outlets live
  together on Manage (owner-only) instead of separate Team and Outlets tabs.
- Catalogue import, barcode labels and the restock plan.
- Reports and outlet comparison.
- **Udhar (credit / khata)** — upcoming feature. Design and accounting belong
  here; not part of the current sale path.

**UX rule:** lives in its own tab or detail page, configured between customers;
never interrupts the counter or competes with the sale path on the home page.

## 3. Low priority + Urgent — "Quick interruptions"

Time-sensitive, but not the reason the app exists. Handle it quickly and return
the person to selling.

- Approvals and requests waiting for an owner - shown as a count chip on the
  Manage icon; the top-bar bell is gone.
- App update available / update prompt, and the Account page for linked
  accounts, appearance and updates.
- Low-stock warnings, a failed sync or an auth/session error.
- Switching business or account.

**UX rule:** a transient toast, banner, chip or compact queue; one-tap
resolution; never a blocking modal on launch and never a new permanent tab.

## 4. Low priority + Not urgent — "Later"

Useful polish and optional capability. It waits in the backlog and does not
consume navigation space or home-page attention until it is promoted.

- Catalogue and stock exports, PDF extras and advanced settings.
- Remembered table sorting/filters and history conveniences.
- Launch-screen and motion polish.
- Visual experiments and optional integrations.

**UX rule:** backlog only. If it becomes important, reclassify it explicitly
into another box first.

## The sale workflow we are building

```
Home search / Cart search ─▶ Product page ─▶ Add to cart / − + ─┐
Nav Scan ──────────────────┘                                   ├─▶ One sale basket ─▶ Cart page ─▶ Record sale ─▶ Bill + PDF
Top-bar cart / floating strip ─────────────────────────────────┘
```

- **One way to sell, many ways in.** Scan, home search, Cart search, the
  top-bar cart and the floating cart strip all work with the same basket. Moving
  between tabs or opening a product page never loses what is already in the
  sale. The floating cart strip spans the phone width and asks for confirmation
  in place before removing the sale; the top bar and Cart page stay available.
- **Cart is the sell page.** The Cart page carries the shared product search
  above the outlet choice and an unboxed basket with the shared - / + quantity
  stepper, so adding another item and checking out happen in one place. There is
  no separate Sales page or Sales tab; the full sales history is one action from
  Reports.
- **Manage runs the shop.** People, keys, outlets and approval queues are one
  owner-only destination with the waiting count on its nav icon.
- **Account is a page.** The top-right account button opens a full Account page
  with linked accounts, Light/Dark appearance and app updates; the top-bar theme
  and bell shortcuts are gone.
- **One outlet for the sale.** The chosen outlet is shared with the product page
  so its stock check is the same shelf the till will sell from.
- **One search rule.** Name and barcode matching live in
  `productMatchesQuery`, shared by the home search, Cart and Inventory.
- **One page grammar.** On phones a page has no Back row or rule; true actions
  share one compact action row, filters and sorts are quiet underline tabs, and
  numerical stats sit directly on the paper without card boxes.
- **One update rule.** Dart/UI changes ship as Shorebird patches and need only a
  restart; only native changes use the full APK updater.

## How we work from here

1. Every new feature, fix or design request is labelled with its box number and
   name before implementation, for example `[1 Sell now]` or
   `[2 Run the shop]`.
2. Its interface placement follows the box: box 1 in the shell/home/direct sell
   path; box 2 in tabs and detail pages; box 3 in transient affordances; box 4
   in the backlog.
3. `docs/BACKLOG.md` records the classification beside shipped work and the
   remaining increments, so priorities stay visible and the app does not turn
   into an unsorted pile of controls.
4. Architecture follows the same split: the urgent sales path shares state
   (`saleBasketProvider`, `selectedSaleOutletProvider`, scan queue) in
   `packages/app_shared`; slower configuration stays in its owning screen and
   repository calls.

## Current classification at a glance

| Box | Work |
|---|---|
| 1 — Sell now | Scan to basket; home product search with direct Add and page takeover while searching; Cart page with the same product search above the outlet and basket; product page add-to-cart with − / +; top-bar live cart button; full-width floating cart strip with inline remove confirmation and keyboard lift; shared basket and outlet; Record sale → bill opens with the redesigned receipt PDF one tap away |
| 2 — Run the shop | Manage (people, keys, approvals, outlets) in one page; pricing config and bulk prices; stock ledger and transfers; import; labels; restock; reports and sales history; **Udhar (upcoming, not now)** |
| 3 — Quick interruptions | Owner approvals/request chip on Manage; update chip and Account update card; low-stock/error feedback; Account page for linked accounts, appearance and switching |
| 4 — Later | Exports; advanced settings; remembered filters; launch-screen and motion polish |
