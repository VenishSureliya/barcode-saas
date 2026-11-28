# Data model

Postgres on Supabase. One customer today, but every row is scoped by `org_id` so a
second shop is a row, not a rewrite.

## Shape

| Table | Holds |
|---|---|
| `orgs` | the shop, its currency |
| `profiles` | one row per employee, keyed by the auth user, with a role |
| `products` | SKU, barcode, cost, price, reorder point |
| `stock_movements` | the ledger: purchases, sales, returns, adjustments, waste |
| `sales` / `sale_items` | what left the shop and for how much |
| `suppliers` | who restocks what |
| `invites` | one-time codes that tie a new login to a shop |
| `heartbeat` | one row, read anonymously, keeps the free project from pausing |

`product_stock` is a view, not a table. Stock on hand is `sum(qty)` over the ledger.

## Three rules that matter

**Stock is derived, never stored.** A scan inserts a movement; it never updates a
running total. Two employees scanning the same product at the same time can't overwrite
each other, and the books can always be rebuilt from the ledger.

**Money is integer paise.** `cost_paise`, `price_paise`, `total_paise`,
`unit_price_paise`. Floats lose rupees once you sum enough rows. Formatting to `â‚¹48.7L`
happens in the UI, not the database.

**The ledger is append-only.** There are `select` and `insert` policies on
`stock_movements`, and no `update` or `delete` - and the same privileges are
revoked from `authenticated`, so a stray write answers `permission denied`
instead of a quiet `204`. Corrections are new movements (`adjustment`), which
leaves an audit trail for free.

## Anonymous access

The publishable key is public: it ships inside the web bundle and the APK. So the
`anon` role is stripped of every privilege in `public` except `select` on
`heartbeat` (`20261128072000_harden_anon.sql`), and default privileges are revoked for
tables and functions created later.

RLS alone was not enough: with the grants in place, `anon` got `204` from
`PATCH /heartbeat` â€” no rows touched, but the request was accepted. With the grants
revoked it gets `permission denied`. A table added later with a sloppy `using (true)`
policy now fails closed instead of leaking.

Verified from outside, with the publishable key and no session:

| Request | Result |
|---|---|
| `GET /heartbeat` | `200 [{"id":true}]` |
| `GET /products`, `/profiles` | `401 permission denied` |
| `POST /products`, `POST/PATCH/DELETE /heartbeat` | `401 permission denied` |
| `POST /rpc/current_org_id` | `401 permission denied` |

## Roles

| Role | Can |
|---|---|
| `staff` | read products/sales/stock, record scans and sales |
| `manager` | + create and edit products, suppliers, invite staff |
| `owner` | + edit the org, change roles |

Enforced by RLS, not by the app. The app is public code; the database is not.

## Migrations

SQL lives in `supabase/migrations/` and is the source of truth for the schema. The
dashboard's table editor is a convenience, not the record.

```powershell
npx supabase@latest login                          # once per machine
npx supabase@latest link --project-ref <ref>       # once per repo clone
npx supabase@latest db push                        # apply new migrations
npx supabase@latest migration list                 # local vs remote state
```

Rules for writing them:

- Never edit a migration that has been pushed. Add another one.
- Additive first: add a column, backfill, drop it in a later release. An app version
  that is still installed must not break mid-rollout.
- `supabase db diff -f <name>` needs Docker; hand-written SQL is fine and used here.

## Keep-alive

Free projects pause after seven days of low activity. `.github/workflows/keep-alive.yml`
selects the `heartbeat` row once a day with the publishable key. Restoring a paused
project is possible for a year, but it needs a dashboard visit and users see errors
until it is done.

## Not built yet

- Editing roles, revoking invites, removing a member (the SQL exists, the UI does not).
- The dashboard still renders mock data from `demo_data.dart`.
- Realtime, offline queue, receipt printing.
