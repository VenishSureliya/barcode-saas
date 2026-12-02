# Data model

Postgres on Supabase. A business is the tenant; it has outlets and people. Every
fact row is scoped by `business_id`, and stock and sales also carry `outlet_id`, so a
second shop is a row, not a rewrite.

## Shape

| Table | Holds |
|---|---|
| `businesses` | the tenant, its currency, and `deleted_at` when it is archived |
| `outlets` | a shop inside the business |
| `profiles` | a person: display name only, keyed by the auth user |
| `memberships` | a person's place in a business: role `owner` or `employee`, unique per `(business, user)` |
| `products` | SKU, barcode, cost, price, reorder point, one price per business |
| `stock_movements` | the ledger: purchases, sales, returns, adjustments, waste, transfers |
| `sales` / `sale_items` | what left an outlet, for how much, at what cost |
| `suppliers` | who restocks what |
| `business_keys` | one-time codes; the key carries the role it grants |
| `join_requests` | someone redeemed a key and is waiting for an owner |
| `change_requests` | an employee's proposed product add, edit or delete |
| `leave_requests` | an owner asking to leave a business with more than one owner |
| `audit_events` | append-only record of decisions and configuration changes |
| `platform_admins` | the developer identity; no policy, no grants |
| `heartbeat` | one row, read anonymously, keeps the free project from pausing |

`product_stock` is a view, not a table. Stock on hand is `sum(qty)` over the ledger,
grouped by product and outlet.

## Rules that matter

**Stock is derived, never stored.** A scan inserts a movement; it never updates a
running total. Two employees scanning the same product at the same time can't overwrite
each other, and the books can always be rebuilt from the ledger. A transfer between
outlets is two rows with a shared `transfer_id`, not an in-transit state.

**Money is integer paise.** `cost_paise`, `price_paise`, `total_paise`,
`unit_price_paise`, `unit_cost_paise`. Floats lose rupees once you sum enough rows.
Formatting to `₹148.7L` happens in the UI, not the database.

**Margin is a fact.** A sale line stores the unit cost that applied when it was sold,
so editing a product's cost tomorrow cannot rewrite last month's margin.

**The ledger is append-only.** There are `select` and `insert` policies on
`stock_movements`, no `update` or `delete`, and the privileges are revoked, so a stray
write answers `permission denied` instead of a quiet `204`. Corrections are new
movements (`adjustment`), which leaves an audit trail for free.

**An outlet is a dimension, not a boundary.** Staff are not assigned to a shop. They
choose the outlet when they sell, and stock is visible everywhere because a seller
needs to know where the item is.

## Who can do what

- A member sees the catalogue and stock of their business, across every outlet.
- An owner edits the catalogue directly; an employee's add, edit or delete is a
  `change_request` that an owner approves. Owners' direct edits are logged too.
- Seats are granted by approval, never by a key alone: redeeming a key writes a
  `join_request`, and any owner decides it. The key is spent on redemption.
- An owner cannot remove another owner, leave alone, or delete a co-owned business.
  Leaving is a `leave_request`; only the developer decides it.
- A business with one owner is archived, not erased, so history survives.

## The developer identity

`platform_admins` is not a role and not a membership. No policy grants a row across
tenants; cross-tenant reads exist only as `admin_*` functions that check the table and
write an `audit_event` before returning. A client can learn one thing about it:
`am_i_platform_admin()` for itself.

The developer account is `dev@stocklyshop.in`. It is created in Auth first, then
`20261202120000_developer_account.sql` gives it a profile name, the
`platform_admins` row, and takes the grant away from the owner's everyday login:

```sql
insert into public.platform_admins (user_id)
select id from auth.users where email = 'dev@stocklyshop.in'
on conflict (user_id) do nothing;
```

There is no second way in: the table has RLS on and no policy, and no function grants
it, so a row can only be added with the service role.

## Anonymous access

The publishable key is public: it ships inside the web bundle and the APK. So the
`anon` role is stripped of every privilege in `public` except `select` on
`heartbeat` (`20261128072000_harden_anon.sql`), and default privileges are revoked for
tables and functions created later.

RLS alone was not enough: with the grants in place, `anon` got `204` from
`PATCH /heartbeat` — no rows touched, but the request was accepted. With the grants
gone, the same call is refused before a policy is consulted.

## Proving it

`supabase/tests/tenancy.sql` acts as four signed-in identities — owner A, owner B of
another business, an employee and the developer — and asserts the allowed and refused
case for each. It runs inside a transaction and rolls back, so it is safe against the
live project, and `Migrate database` runs it there after every migration:

```powershell
node scripts/run-sql-file.mjs supabase/tests/tenancy.sql
```

The two rules that are easy to get wrong are checked there explicitly: an employee
cannot write into another tenant, and an employee cannot read the audit log or the
key table.
