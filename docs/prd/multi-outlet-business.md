# PRD: businesses, outlets and roles

Status: draft, awaiting review. Domain model and permission matrix are decided;
the three items marked **Open** carry a default that will be built unless
changed.

## Problem Statement

GStock today assumes one shop owned by one person. A person signs up, the
account is permanently tied to a single business, and every product, sale and
stock movement belongs to that business as a whole. There is no way to
represent two outlets, no way for a second owner to exist as an equal, and one
global role (`owner`, `manager`, `staff`) for everyone.

That breaks in four places for a real shopowner:

- A second outlet cannot exist. Stock, sales and staff cannot be attributed to
  a shop, so "which outlet is doing better?" has no answer.
- A partner cannot be an owner without sharing a password, and there is no rule
  for what happens when one partner wants out.
- An employee is either trusted with everything or blocked, and there is no
  record of who changed a price.
- The owner cannot tell what happened in the business yesterday, or who did it.

## Solution

Model the business explicitly:

- A **business** is the tenant. It has one or more **owners**, all equal.
- A business has one or more **outlets**. Stock and sales belong to an outlet;
  the catalogue and prices belong to the business.
- People join a business by redeeming a **one-time key**, which creates a
  **join request** that an existing owner approves. The same flow serves
  co-owners and employees; the key carries the role.
- Employees can do the daily work across every outlet, but every catalogue
  change they propose needs an owner's approval before it takes effect.
- Every decision — approval, rejection, join, leave, product change — is
  recorded in an account-level **audit log** the owners can read.
- A platform **developer** has a separate interface outside the business app,
  for support: a directory of businesses and owners, and the queue of owners
  who have asked to leave.

One sentence for the access model: **the owner sees the business, the employee
sees the shop floor, the developer sees the platform and is always on the
record.**

## User Stories

### Business owner

1. As a business owner, I want to create a business with my name and the
   business name, so that I can start tracking stock and sales immediately.
2. As a business owner, I want the business to start with one outlet, so that I
   can sell before I open the second shop.
3. As a business owner, I want to add, rename and close outlets, so the
   business reflects the shops I actually run.
4. As a business owner, I want to invite a co-owner with a one-time key, so a
   partner can join without me sharing my password.
5. As a business owner, I want to review and approve a co-owner's join request,
   so nobody joins my business without my consent.
6. As a business owner, I want every owner to be equal once there are two, so
   no partner is a second-class owner.
7. As a business owner, I want to see join requests in the app when someone
   redeems a key, so approvals are not missed.
8. As a business owner, I want to invite an employee with a one-time key, so
   staff can sign themselves up.
9. As a business owner, I want to approve or reject an employee's join request,
   so only people I know get access.
10. As a business owner, I want the employee list with name, role, status and
    join date, so I know who has access.
11. As a business owner, I want to deactivate an employee, so someone who
    leaves loses access immediately while their history stays intact.
12. As a business owner, I want to see each product change an employee
    requests, with what changed and who asked, so approving is a decision and
    not a guess.
13. As a business owner, I want to approve or reject a change in one action, so
    the catalogue stays controlled.
14. As a business owner, I want my own product changes to apply immediately but
    still be recorded, so I am not slowed down and my partners can see what I
    did.
15. As a business owner, I want to see activity by owner and by employee, so
    every decision is attributable.
16. As a business owner, I want to see stock per outlet and stock overall, so I
    know what is where.
17. As a business owner, I want to move stock between outlets in one action, so
    the ledger is correct after a delivery run.
18. As a business owner, I want to compare outlets on revenue, sale count,
    items sold, gross margin, stock value, low stock count and the top five
    sold items, so I can see which shop needs attention.
19. As a business owner, I want to switch between the businesses I belong to,
    so one login covers all of them.
20. As the only owner, I want to delete the business, so it stops existing when
    I close it.
21. As one of several owners, I want to request to leave instead of forcing a
    deletion, so my partner keeps the business.
22. As an owner, I want to be blocked from removing the last owner, so a
    business can never be orphaned.

### Employee

23. As an employee, I want to join a business with a key my owner gave me, so I
    do not need an account created for me.
24. As an employee, I want to see stock and the catalogue across all outlets,
    so I can sell without asking which shop has an item.
25. As an employee, I want to choose the outlet a sale comes from, so stock
    leaves the right shop.
26. As an employee, I want to request a new product, so the catalogue can grow
    from the counter.
27. As an employee, I want to edit or remove a product and have an owner
    approve it, so I am neither blocked nor unchecked.
28. As an employee, I want to see my own totals for the day and month, plus
    outlet and business totals and profit, so I know how I am doing.
29. As an employee, I want to see which of my changes are pending, approved or
    rejected, so I am not left guessing.

### Developer

30. As the developer, I want a separate interface with a directory of
    businesses, outlets and owners, so I can support customers.
31. As the developer, I want to see and decide owner leave requests, so a
    partner can exit without either owner deleting the business.
32. As the developer, I want every action I take recorded in the audit log, so
    privileged access is accountable.

## Implementation Decisions

### Domain model

- **Business** — the tenant. Renamed from `orgs`; the UI already says
  "business" and the code should say what the domain says.
- **Outlet** — belongs to a business; has a name, optional address, active flag.
- **Membership** — a person's place in a business: `(business, user)` unique,
  role `owner | employee`, active flag. A person can hold memberships in
  several businesses.
- **Profile** — the person: display name and nothing else. Identity is not a
  membership.
- **Product** — business-wide catalogue. One price per business, as decided. A
  product is never hard-deleted because sales and stock reference it; removal
  is deactivation.
- **StockMovement** — append-only ledger, now carrying `outlet_id`. Stock on
  hand is always derived, never stored. Transfers write the out and in sides in
  one transaction with a shared transfer id; no in-transit state.
- **Sale / SaleItem** — a sale belongs to an outlet. The line stores the cost
  at the time of sale, so margin cannot be rewritten by a later cost change.
- **Business key / JoinRequest** — a one-time key carrying a role; redeeming it
  opens a request; any owner approves or rejects. A key is spent when redeemed.
- **ChangeRequest** — a proposed product add, edit or delete, with the diff,
  the requester and the decision. One pending request per product; a later
  request replaces an earlier pending one.
- **LeaveRequest** — an owner asking to leave a business that has more than one
  owner. Only the developer decides it.
- **AuditEvent** — append-only record of decisions and configuration changes
  (joins, approvals, product edits, outlet changes, owner departures). Sales
  and stock stay in their own tables; the audit log is for decisions.

### Roles and permissions

Two business roles only: `owner` and `employee`. The existing `manager` role is
removed. The developer is not a business role and is not stored in a membership.

| Capability | Owner | Employee |
|---|---|---|
| See catalogue and stock across all outlets | yes | yes |
| Ring a sale or record stock at a chosen outlet | yes | yes |
| See revenue, profit, outlet comparison, reports | yes | yes |
| Add / edit / remove a product | immediately, logged | request, owner approves |
| Move stock between outlets | yes | no |
| Team list, join requests, change approvals | yes | no |
| Invite owners or employees | yes | no |
| Create or close outlets | yes | no |
| Delete the business (only owner) | yes | no |
| Leave a multi-owner business | request, developer decides | n/a |

Employees see all money figures in this tranche. That means they can also read
cost prices, because profit cannot be computed without them. Per-employee
visibility settings are a later feature, not part of this model.

### Ownership invariants

- A person creating a business becomes its first owner.
- Every owner has identical rights; there is no primary owner.
- The last owner cannot leave, and cannot be removed. A single-owner business
  is deleted, not abandoned.
- With two or more owners, no owner can remove another, leave on their own, or
  delete the business. Leaving becomes a request to the developer.
- Deactivation keeps history: sales and stock rows stay attributable to the
  person after they lose access.

### Developer access

- Developer identity lives in a dedicated platform-admin table, never in a
  membership or a client-side claim.
- Cross-tenant reads and writes are reachable **only** through named
  server-side functions that check that table and write an audit event. No Row
  Level Security policy grants a business row across tenants.
- The developer interface is a separate route and shell in the web client,
  gated on that identity. No business navigation is shown there.
- Version one: business directory (businesses, outlets, owners, counts) and the
  leave-request queue. Not a business editor.

### Data and migration

- One forward migration, applied to a database that holds no real data. The
  old `invites` table is replaced by keys and join requests; the old
  single-business columns are backfilled into memberships and one outlet.
- Fact tables gain `outlet_id` and keep `business_id`, so comparison and
  jurisdiction checks are both cheap.
- Seeded data is minimal: one business, two outlets, a handful of products and
  enough sales to make the dashboard real. No invented history.
- Aggregate queries for reports run through functions that assert membership
  once, instead of duplicating the rule in every view.

### Open, with a default

- **Deleting a business archives it.** Memberships are revoked and the business
  disappears for everyone, but rows are retained so history and the audit log
  stay honest. If true erasure is wanted, that becomes a purge job with a
  retention window.
- **The first outlet is created with the business**, named after it, and can be
  renamed. Nobody has to create an outlet before their first sale.
- **The first developer is seeded by SQL**, not through the app. Version one
  has no UI for granting developer access.

## Testing Decisions

Good tests assert observable behaviour: a rule holds for every path that can
reach it, and a permission is proven from the outside.

- **Domain rules** live in the Flutter-free core and are unit-tested: ownership
  invariants, join-request transitions, change-request transitions, and the
  role/permission matrix as a pure function (`can(role, action)`).
- **Permissions are proven against the database**, not assumed. A SQL assertion
  script signs in as three seeded identities — owner of business A, owner of
  business B, employee of A — and asserts what each can read and write. This
  follows the expectations already written in the data documentation, where
  each endpoint's allowed and refused cases are listed.
- **Screens** are widget-tested with the existing signed-in test harness and
  fake repositories, in the style of the current dashboard and accessibility
  suites.
- The one thing not tested by unit tests is Row Level Security itself; it is
  only real when the database enforces it, so it is tested there.

## Out of Scope

- Push notifications. Requests appear in the app; device tokens and Firebase
  come later, so no new native dependency in this tranche.
- Per-outlet pricing.
- Assigning employees to outlets; the outlet is chosen at sale time.
- Per-employee visibility settings.
- Attendance, shifts, payroll.
- Supplier purchase ordering.
- Billing and plan limits.
- Multi-currency, offline mode.
- Hard purge of a deleted business.
- A developer business editor beyond the directory and leave queue.

## Further Notes

Build order: schema and policies first, then the Flutter-free domain, then the
data layer, then the screens. The permission model is the product here; screens
are the cheapest thing to change afterwards.

The current client ships with `0.1.0+8` and a Shorebird patch on top. The
client changes in this tranche are Dart-only, so they can ride a patch, but the
database must be migrated first and the old single-business app must keep
working until the new client is live.
