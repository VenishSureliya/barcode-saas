-- Third pass: a business, its outlets, and the people who run it.
--
-- The first schema modelled one shop per account: `orgs` was the tenant,
-- `profiles` fused a person with their membership, and the role was
-- business-wide. That cannot express a customer with two outlets, a second
-- owner who is an equal, or an employee whose catalogue change should be
-- checked before it lands.
--
-- What this migration does, in order:
--
--   1. `orgs` becomes `businesses`; `profiles` becomes a person again.
--   2. `memberships` is the person's place in a business - one per (business,
--      user) - so one login can hold places in several businesses.
--   3. `outlets` exist, and stock and sales carry one. The outlet is a
--      dimension on transactions, not a permission boundary: staff choose it
--      when they sell, because that is the moment it matters.
--   4. Joining is a request, not a grant. A one-time key opens it and any
--      owner decides it - the same path for a co-owner and for an employee.
--   5. Catalogue changes by an employee are requests; an owner applies them.
--   6. Decisions are recorded in `audit_events`, separate from the facts in
--      `sales` and `stock_movements`.
--   7. A platform administrator is not a business role and never appears in a
--      policy. Cross-tenant access is only reachable through the functions at
--      the bottom of this file, which check the table and write an audit row.
--
-- Money stays integer paise, and the ledger stays append-only.

-- ---------------------------------------------------------------------------
-- 1. Retire the parts of the old model that encoded "one shop".
-- ---------------------------------------------------------------------------

drop policy if exists orgs_read on public.orgs;
drop policy if exists orgs_update on public.orgs;
drop policy if exists profiles_read on public.profiles;
drop policy if exists profiles_insert on public.profiles;
drop policy if exists profiles_update on public.profiles;
drop policy if exists products_read on public.products;
drop policy if exists products_insert on public.products;
drop policy if exists products_update on public.products;
drop policy if exists movements_read on public.stock_movements;
drop policy if exists movements_insert on public.stock_movements;
drop policy if exists sales_read on public.sales;
drop policy if exists sales_insert on public.sales;
drop policy if exists sale_items_read on public.sale_items;
drop policy if exists sale_items_insert on public.sale_items;
drop policy if exists suppliers_read on public.suppliers;
drop policy if exists suppliers_write on public.suppliers;
drop policy if exists invites_read on public.invites;
drop policy if exists invites_insert on public.invites;

drop function if exists public.create_org(text, text);
drop function if exists public.claim_invite(text, text);
drop function if exists public.current_org_id();
drop function if exists public.my_role();

-- `invites` is replaced by one-time keys plus join requests. It is empty.
drop table public.invites;

-- The two roles the business actually has. `manager` was a third level that
-- never existed in practice.
create type public.business_role as enum ('owner', 'employee');

-- Every pending/decided workflow in the app shares one shape.
create type public.request_status as enum (
  'pending',
  'approved',
  'rejected',
  'cancelled'
);

create type public.change_kind as enum ('add', 'edit', 'delete');

alter table public.orgs rename to businesses;

-- Rename before any backfill, so the new code only ever reads `business_id`.
alter table public.products rename column org_id to business_id;
alter table public.stock_movements rename column org_id to business_id;
alter table public.sales rename column org_id to business_id;
alter table public.suppliers rename column org_id to business_id;

alter index public.stock_movements_org_idx rename to stock_movements_business_idx;
alter index public.sales_org_idx rename to sales_business_idx;

alter table public.businesses
  add column deleted_at timestamptz;

-- ---------------------------------------------------------------------------
-- 2. People and their memberships.
-- ---------------------------------------------------------------------------

create table public.memberships (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role public.business_role not null default 'employee',
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (business_id, user_id)
);

create index memberships_user_idx
  on public.memberships (user_id) where active;

-- Backfill: every existing profile becomes a membership in its old org, with
-- the old role collapsed onto the two that survive.
insert into public.memberships (business_id, user_id, role, active, created_at)
select p.org_id,
       p.id,
       case p.role
         when 'owner' then 'owner'::public.business_role
         else 'employee'::public.business_role
       end,
       p.active,
       p.created_at
  from public.profiles p;

-- A profile is now only the person. The business fields moved to memberships.
alter table public.profiles
  drop column org_id,
  drop column role,
  drop column active;

drop type public.member_role;

-- ---------------------------------------------------------------------------
-- 3. Outlets, and the outlet on every fact.
-- ---------------------------------------------------------------------------

create table public.outlets (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  name text not null,
  address text,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create index outlets_business_idx
  on public.outlets (business_id);

-- One outlet for every business that already exists, named after it. Nobody
-- should be blocked from their first sale by a migration.
insert into public.outlets (business_id, name, created_at)
select b.id, b.name, b.created_at
  from public.businesses b;

alter table public.stock_movements
  add column outlet_id uuid references public.outlets (id),
  add column transfer_id uuid;

update public.stock_movements m
   set outlet_id = o.id
  from public.outlets o
 where o.business_id = m.business_id;

alter table public.stock_movements alter column outlet_id set not null;

create index stock_movements_outlet_idx
  on public.stock_movements (outlet_id, created_at desc);
create index stock_movements_transfer_idx
  on public.stock_movements (transfer_id) where transfer_id is not null;

alter table public.sales
  add column outlet_id uuid references public.outlets (id);

update public.sales s
   set outlet_id = o.id
  from public.outlets o
 where o.business_id = s.business_id;

alter table public.sales alter column outlet_id set not null;

create index sales_outlet_idx on public.sales (outlet_id, sold_at desc);

-- Margin is a fact: the cost that applied when the line was sold, not whatever
-- the product costs today.
alter table public.sale_items
  add column unit_cost_paise bigint not null default 0
    check (unit_cost_paise >= 0);

update public.sale_items si
   set unit_cost_paise = p.cost_paise
  from public.products p
 where p.id = si.product_id;

-- Stock on hand, per outlet. Still a view, still cannot drift.
drop view public.product_stock;

create view public.product_stock
with (security_invoker = true) as
select
  p.id as product_id,
  p.business_id,
  m.outlet_id,
  coalesce(sum(m.qty), 0)::numeric(12, 3) as qty_on_hand,
  max(m.created_at) as last_movement_at
from public.products p
left join public.stock_movements m on m.product_id = p.id
group by p.id, m.outlet_id;

grant select on public.product_stock to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Joining, changing the catalogue, leaving, and the audit log.
-- ---------------------------------------------------------------------------

create table public.business_keys (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  -- The key carries the role, so there is one joining flow, not two.
  role public.business_role not null,
  code text not null unique
    default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12)),
  created_by uuid references public.profiles (id) default auth.uid(),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '14 days',
  revoked_at timestamptz,
  used_by uuid references auth.users (id),
  used_at timestamptz
);

create index business_keys_business_idx
  on public.business_keys (business_id, created_at desc);

create table public.join_requests (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  -- The name they gave when redeeming, so an owner can decide without being
  -- able to read the profile of someone who is not a member yet.
  member_name text not null,
  role public.business_role not null,
  key_id uuid references public.business_keys (id),
  status public.request_status not null default 'pending',
  requested_at timestamptz not null default now(),
  decided_by uuid references auth.users (id),
  decided_at timestamptz,
  note text
);

-- One open request per person per business, so an owner cannot be asked twice.
create unique index join_requests_open_idx
  on public.join_requests (business_id, user_id) where status = 'pending';

create index join_requests_business_idx
  on public.join_requests (business_id, status, requested_at desc);

create table public.change_requests (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  -- Null for an addition: there is no product yet.
  product_id uuid references public.products (id) on delete cascade,
  kind public.change_kind not null,
  payload jsonb not null default '{}'::jsonb,
  requested_by uuid not null references public.profiles (id) default auth.uid(),
  status public.request_status not null default 'pending',
  requested_at timestamptz not null default now(),
  decided_by uuid references auth.users (id),
  decided_at timestamptz,
  note text
);

-- One pending change per product. A newer request replaces the pending one
-- instead of stacking decisions on a version nobody has looked at.
create unique index change_requests_open_idx
  on public.change_requests (product_id)
  where status = 'pending' and product_id is not null;

create index change_requests_business_idx
  on public.change_requests (business_id, status, requested_at desc);

create table public.leave_requests (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  status public.request_status not null default 'pending',
  requested_at timestamptz not null default now(),
  decided_by uuid references auth.users (id),
  decided_at timestamptz,
  note text
);

create unique index leave_requests_open_idx
  on public.leave_requests (business_id, user_id) where status = 'pending';

create table public.audit_events (
  id bigint generated always as identity primary key,
  business_id uuid references public.businesses (id) on delete cascade,
  actor_id uuid references auth.users (id),
  action text not null,
  subject text,
  detail jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index audit_events_business_idx
  on public.audit_events (business_id, created_at desc);

-- Not a membership and not a JWT claim: a row here is the only way to reach
-- another tenant.
create table public.platform_admins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- 5. Helpers. SECURITY DEFINER so a policy can read memberships without
--    re-entering the RLS of memberships, which would recurse.
-- ---------------------------------------------------------------------------

create function public.my_business_ids()
returns setof uuid
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select m.business_id
    from public.memberships m
   where m.user_id = auth.uid()
     and m.active
$$;

create function public.is_member(biz uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
      from public.memberships m
     where m.user_id = auth.uid()
       and m.business_id = biz
       and m.active
  )
$$;

create function public.is_owner(biz uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
      from public.memberships m
     where m.user_id = auth.uid()
       and m.business_id = biz
       and m.role = 'owner'
       and m.active
  )
$$;

create function public.is_platform_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.platform_admins a where a.user_id = auth.uid()
  )
$$;

-- An owner may read the name of a person who works in one of their businesses.
-- An employee may not read the team, and nobody may read a stranger: the join
-- request carries the name it needs.
create function public.shares_owned_business(person uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
      from public.memberships mine
      join public.memberships theirs on theirs.business_id = mine.business_id
     where mine.user_id = auth.uid()
       and mine.active
       and mine.role = 'owner'
       and theirs.user_id = person
  )
$$;

revoke execute on function public.my_business_ids() from public, anon;
revoke execute on function public.is_member(uuid) from public, anon;
revoke execute on function public.is_owner(uuid) from public, anon;
revoke execute on function public.is_platform_admin() from public, anon;
revoke execute on function public.shares_owned_business(uuid) from public, anon;
grant execute on function public.my_business_ids() to authenticated;
grant execute on function public.is_member(uuid) to authenticated;
grant execute on function public.is_owner(uuid) to authenticated;
grant execute on function public.shares_owned_business(uuid) to authenticated;

-- The only thing a client may know about the developer table is whether it is
-- the developer. It reveals nothing about anyone else.
create function public.am_i_platform_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.is_platform_admin()
$$;

revoke execute on function public.am_i_platform_admin() from public, anon;
grant execute on function public.am_i_platform_admin() to authenticated;

-- ---------------------------------------------------------------------------
-- 6. Row Level Security. Nothing here widens a query across tenants.
-- ---------------------------------------------------------------------------

alter table public.businesses enable row level security;
alter table public.memberships enable row level security;
alter table public.outlets enable row level security;
alter table public.business_keys enable row level security;
alter table public.join_requests enable row level security;
alter table public.change_requests enable row level security;
alter table public.leave_requests enable row level security;
alter table public.audit_events enable row level security;
alter table public.platform_admins enable row level security;

create policy businesses_read on public.businesses
  for select to authenticated
  using (id in (select public.my_business_ids()) and deleted_at is null);

create policy businesses_update on public.businesses
  for update to authenticated
  using (public.is_owner(id) and deleted_at is null)
  with check (public.is_owner(id));

create policy profiles_read on public.profiles
  for select to authenticated
  using (id = auth.uid() or public.shares_owned_business(profiles.id));

create policy profiles_update on public.profiles
  for update to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());

-- A person always reads their own place. The team list is for owners, so an
-- employee cannot enumerate colleagues.
create policy memberships_read on public.memberships
  for select to authenticated
  using (user_id = auth.uid() or public.is_owner(business_id));

create policy outlets_read on public.outlets
  for select to authenticated
  using (business_id in (select public.my_business_ids()));

create policy outlets_insert on public.outlets
  for insert to authenticated
  with check (public.is_owner(business_id));

create policy outlets_update on public.outlets
  for update to authenticated
  using (public.is_owner(business_id))
  with check (public.is_owner(business_id));

create policy products_read on public.products
  for select to authenticated
  using (business_id in (select public.my_business_ids()));

-- Only an owner edits the catalogue. An employee's path is a change request.
create policy products_insert on public.products
  for insert to authenticated
  with check (public.is_owner(business_id));

create policy products_update on public.products
  for update to authenticated
  using (public.is_owner(business_id))
  with check (public.is_owner(business_id));

create policy movements_read on public.stock_movements
  for select to authenticated
  using (business_id in (select public.my_business_ids()));

create policy movements_insert on public.stock_movements
  for insert to authenticated
  with check (
    business_id in (select public.my_business_ids())
    and created_by = auth.uid()
    and exists (
      select 1
        from public.outlets o
       where o.id = stock_movements.outlet_id
         and o.business_id = stock_movements.business_id
    )
    and exists (
      select 1
        from public.products p
       where p.id = stock_movements.product_id
         and p.business_id = stock_movements.business_id
    )
    -- Moving stock between shops is an owner action.
    and (
      stock_movements.kind not in ('transfer_out', 'transfer_in')
      or public.is_owner(stock_movements.business_id)
    )
  );

create policy sales_read on public.sales
  for select to authenticated
  using (
    business_id in (select public.my_business_ids())
    and (created_by = auth.uid() or public.is_owner(business_id))
  );

create policy sales_insert on public.sales
  for insert to authenticated
  with check (
    business_id in (select public.my_business_ids())
    and created_by = auth.uid()
    and exists (
      select 1
        from public.outlets o
       where o.id = sales.outlet_id
         and o.business_id = sales.business_id
    )
  );

create policy sale_items_read on public.sale_items
  for select to authenticated
  using (
    exists (
      select 1
        from public.sales s
       where s.id = sale_items.sale_id
         and (s.created_by = auth.uid() or public.is_owner(s.business_id))
    )
  );

create policy sale_items_insert on public.sale_items
  for insert to authenticated
  with check (
    exists (
      select 1
        from public.sales s
       where s.id = sale_items.sale_id
         and (s.created_by = auth.uid() or public.is_owner(s.business_id))
    )
    and exists (
      select 1
        from public.products p
        join public.sales s on s.id = sale_items.sale_id
       where p.id = sale_items.product_id
         and p.business_id = s.business_id
    )
  );

create policy suppliers_read on public.suppliers
  for select to authenticated
  using (business_id in (select public.my_business_ids()));

create policy suppliers_write on public.suppliers
  for all to authenticated
  using (public.is_owner(business_id))
  with check (public.is_owner(business_id));

-- Only owners mint and read keys. Redeeming one is a function, because the
-- caller is not a member yet and could not read the row under RLS.
create policy business_keys_read on public.business_keys
  for select to authenticated
  using (public.is_owner(business_id));

create policy business_keys_insert on public.business_keys
  for insert to authenticated
  with check (public.is_owner(business_id) and created_by = auth.uid());

create policy join_requests_read on public.join_requests
  for select to authenticated
  using (user_id = auth.uid() or public.is_owner(business_id));

create policy change_requests_read on public.change_requests
  for select to authenticated
  using (requested_by = auth.uid() or public.is_owner(business_id));

create policy change_requests_insert on public.change_requests
  for insert to authenticated
  with check (
    requested_by = auth.uid()
    and public.is_member(business_id)
    and (
      product_id is null
      or exists (
        select 1
          from public.products p
         where p.id = change_requests.product_id
           and p.business_id = change_requests.business_id
      )
    )
  );

create policy leave_requests_read on public.leave_requests
  for select to authenticated
  using (user_id = auth.uid() or public.is_owner(business_id));

create policy leave_requests_insert on public.leave_requests
  for insert to authenticated
  with check (user_id = auth.uid() and public.is_owner(business_id));

-- The owners read the log; only the functions below write it.
create policy audit_events_read on public.audit_events
  for select to authenticated
  using (business_id in (select public.my_business_ids()) and public.is_owner(business_id));

-- `platform_admins` has RLS on and no policy at all: a client cannot see it,
-- and a missing grant fails before a policy is consulted.

-- ---------------------------------------------------------------------------
-- 7. Table privileges. RLS filters rows; a missing grant refuses the statement.
-- ---------------------------------------------------------------------------

revoke all on public.memberships, public.outlets, public.business_keys,
  public.join_requests, public.change_requests, public.leave_requests,
  public.audit_events, public.platform_admins
  from anon, authenticated;

grant select, update (name, currency) on public.businesses to authenticated;
grant select, update (full_name) on public.profiles to authenticated;
grant select on public.memberships to authenticated;
grant select, insert, update (name, address, active) on public.outlets to authenticated;
grant select, insert,
  update (sku, barcode, name, category, unit, cost_paise, price_paise, reorder_point, active)
  on public.products to authenticated;
grant select, insert on public.stock_movements to authenticated;
grant select, insert on public.sales to authenticated;
grant select, insert on public.sale_items to authenticated;
grant select, insert, update, delete on public.suppliers to authenticated;
grant select, insert (business_id, role, expires_at) on public.business_keys to authenticated;
grant select on public.join_requests to authenticated;
grant select, insert (business_id, product_id, kind, payload, requested_by)
  on public.change_requests to authenticated;
grant select, insert (business_id, user_id, note) on public.leave_requests to authenticated;
grant select on public.audit_events to authenticated;

-- ---------------------------------------------------------------------------
-- 8. Writes with invariants. Every one of these is executable by a signed-in
--    user but decides for itself what that user may do.
-- ---------------------------------------------------------------------------

create function public.create_business(
  business_name text,
  owner_name text,
  first_outlet text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  new_business uuid;
  new_outlet uuid;
  clean_business text := btrim(coalesce(business_name, ''));
  clean_owner text := btrim(coalesce(owner_name, ''));
  clean_outlet text := btrim(coalesce(first_outlet, ''));
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;
  if length(clean_business) = 0 then
    raise exception 'Give the business a name.';
  end if;
  if length(clean_owner) = 0 then
    raise exception 'Give your name.';
  end if;

  insert into public.profiles (id, full_name)
  values (auth.uid(), clean_owner)
  on conflict (id) do nothing;

  insert into public.businesses (name)
  values (clean_business)
  returning id into new_business;

  insert into public.outlets (business_id, name)
  values (
    new_business,
    case when length(clean_outlet) = 0 then clean_business else clean_outlet end
  )
  returning id into new_outlet;

  insert into public.memberships (business_id, user_id, role)
  values (new_business, auth.uid(), 'owner');

  insert into public.audit_events (business_id, actor_id, action, subject)
  values (
    new_business,
    auth.uid(),
    'business.created',
    new_business::text
  );

  return jsonb_build_object(
    'business_id', new_business,
    'outlet_id', new_outlet,
    'business_name', clean_business
  );
end;
$$;

create function public.redeem_business_key(key_code text, member_name text)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  found_key public.business_keys;
  clean_name text := btrim(coalesce(member_name, ''));
  request_id uuid;
  business_name text;
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;
  if length(clean_name) = 0 then
    raise exception 'Give your name.';
  end if;

  select k.* into found_key
    from public.business_keys k
   where k.code = upper(btrim(coalesce(key_code, '')))
     for update;

  if not found then
    raise exception 'That business key is not valid.';
  end if;
  if found_key.revoked_at is not null then
    raise exception 'That business key was revoked.';
  end if;
  if found_key.used_at is not null then
    raise exception 'That business key has already been used.';
  end if;
  if found_key.expires_at < now() then
    raise exception 'That business key has expired.';
  end if;

  -- A person already in the business does not need to ask again.
  if exists (
    select 1
      from public.memberships m
     where m.business_id = found_key.business_id
       and m.user_id = auth.uid()
       and m.active
  ) then
    raise exception 'You already belong to this business.';
  end if;

  insert into public.profiles (id, full_name)
  values (auth.uid(), clean_name)
  on conflict (id) do nothing;

  insert into public.join_requests (business_id, user_id, member_name, role, key_id)
  values (found_key.business_id, auth.uid(), clean_name, found_key.role, found_key.id)
  returning id into request_id;

  -- One-time use, spent on redemption rather than approval: a key that
  -- survived a rejection would let someone retry without the owner's consent.
  update public.business_keys
     set used_by = auth.uid(), used_at = now()
   where id = found_key.id;

  select b.name into business_name
    from public.businesses b
   where b.id = found_key.business_id;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    found_key.business_id,
    auth.uid(),
    'join.requested',
    request_id::text,
    jsonb_build_object('role', found_key.role)
  );

  return jsonb_build_object(
    'request_id', request_id,
    'business_id', found_key.business_id,
    'business_name', business_name,
    'role', found_key.role
  );
end;
$$;

-- What an invitee can see about their own request. They are not a member yet,
-- so the business row is unreadable to them under RLS; the name comes from this
-- definer function instead.
create function public.my_join_requests()
returns table (
  request_id uuid,
  business_id uuid,
  business_name text,
  role public.business_role,
  status public.request_status,
  requested_at timestamptz,
  note text
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;

  return query
  select r.id,
         r.business_id,
         b.name,
         r.role,
         r.status,
         r.requested_at,
         r.note
    from public.join_requests r
    join public.businesses b on b.id = r.business_id
   where r.user_id = auth.uid()
   order by r.requested_at desc;
end;
$$;

create function public.revoke_business_key(key_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  key public.business_keys;
begin
  select * into key
    from public.business_keys k
   where k.id = key_id
     for update;

  if not found then
    raise exception 'That key does not exist.';
  end if;
  if not public.is_owner(key.business_id) then
    raise exception 'Only an owner can revoke a key.';
  end if;
  if key.used_at is not null then
    raise exception 'That key has already been used.';
  end if;

  update public.business_keys
     set revoked_at = now()
   where id = key.id
     and revoked_at is null;
end;
$$;

create function public.decide_join_request(
  request_id uuid,
  approve boolean,
  decision_note text default null
)
returns public.request_status
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  request public.join_requests;
begin
  select * into request
    from public.join_requests
   where id = request_id
     for update;

  if not found then
    raise exception 'That request does not exist.';
  end if;
  if request.status <> 'pending' then
    raise exception 'That request has already been decided.';
  end if;
  if not public.is_owner(request.business_id) then
    raise exception 'Only an owner can decide this request.';
  end if;

  if approve then
    insert into public.memberships (business_id, user_id, role)
    values (request.business_id, request.user_id, request.role)
    on conflict (business_id, user_id) do update
      set role = excluded.role,
          active = true;

    update public.join_requests
       set status = 'approved',
           decided_by = auth.uid(),
           decided_at = now(),
           note = decision_note
     where id = request.id;

    insert into public.audit_events (business_id, actor_id, action, subject, detail)
    values (
      request.business_id,
      auth.uid(),
      'join.approved',
      request.user_id::text,
      jsonb_build_object('role', request.role)
    );
    return 'approved';
  end if;

  update public.join_requests
     set status = 'rejected',
         decided_by = auth.uid(),
         decided_at = now(),
         note = decision_note
   where id = request.id;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    request.business_id,
    auth.uid(),
    'join.rejected',
    request.user_id::text,
    jsonb_build_object('role', request.role, 'note', decision_note)
  );
  return 'rejected';
end;
$$;

create function public.request_product_change(
  business_id uuid,
  kind public.change_kind,
  product_id uuid,
  payload jsonb
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  request_id uuid;
begin
  if not public.is_member(business_id) then
    raise exception 'You do not belong to this business.';
  end if;
  if public.is_owner(business_id) then
    raise exception 'Owners edit the catalogue directly.';
  end if;
  if kind <> 'add' then
    if product_id is null then
      raise exception 'Say which product this change is for.';
    end if;
    if not exists (
      select 1
        from public.products p
       where p.id = product_id
         and p.business_id = request_product_change.business_id
    ) then
      raise exception 'That product is not in this business.';
    end if;

    -- A second request for the same product replaces the pending one.
    update public.change_requests
       set status = 'cancelled',
           decided_by = auth.uid(),
           decided_at = now(),
           note = 'Replaced by a newer request.'
     where change_requests.product_id = request_product_change.product_id
       and status = 'pending';
  elsif product_id is not null then
    raise exception 'An addition is not attached to an existing product.';
  end if;

  insert into public.change_requests (business_id, product_id, kind, payload, requested_by)
  values (business_id, product_id, kind, coalesce(payload, '{}'::jsonb), auth.uid())
  returning id into request_id;

  return request_id;
end;
$$;

create function public.decide_change_request(
  request_id uuid,
  approve boolean,
  decision_note text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  request public.change_requests;
  applied uuid;
begin
  select * into request
    from public.change_requests
   where id = request_id
     for update;

  if not found then
    raise exception 'That request does not exist.';
  end if;
  if request.status <> 'pending' then
    raise exception 'That request has already been decided.';
  end if;
  if not public.is_owner(request.business_id) then
    raise exception 'Only an owner can decide this request.';
  end if;

  if approve then
    if request.kind = 'add' then
      if length(btrim(coalesce(request.payload ->> 'name', ''))) = 0
         or length(btrim(coalesce(request.payload ->> 'sku', ''))) = 0 then
        raise exception 'A product needs a name and a SKU.';
      end if;

      insert into public.products (
        business_id, sku, barcode, name, category, unit,
        cost_paise, price_paise, reorder_point
      )
      values (
        request.business_id,
        btrim(request.payload ->> 'sku'),
        nullif(btrim(coalesce(request.payload ->> 'barcode', '')), ''),
        btrim(request.payload ->> 'name'),
        nullif(btrim(coalesce(request.payload ->> 'category', '')), ''),
        coalesce(nullif(btrim(coalesce(request.payload ->> 'unit', '')), ''), 'pc'),
        coalesce((request.payload ->> 'cost_paise')::bigint, 0),
        coalesce((request.payload ->> 'price_paise')::bigint, 0),
        coalesce((request.payload ->> 'reorder_point')::numeric, 0)
      )
      returning id into applied;

    elsif request.kind = 'edit' then
      update public.products p
         set sku = case when request.payload ? 'sku' then request.payload ->> 'sku' else p.sku end,
             barcode = case when request.payload ? 'barcode' then nullif(request.payload ->> 'barcode', '') else p.barcode end,
             name = case when request.payload ? 'name' then request.payload ->> 'name' else p.name end,
             category = case when request.payload ? 'category' then nullif(request.payload ->> 'category', '') else p.category end,
             unit = case when request.payload ? 'unit' then request.payload ->> 'unit' else p.unit end,
             cost_paise = case when request.payload ? 'cost_paise' then (request.payload ->> 'cost_paise')::bigint else p.cost_paise end,
             price_paise = case when request.payload ? 'price_paise' then (request.payload ->> 'price_paise')::bigint else p.price_paise end,
             reorder_point = case when request.payload ? 'reorder_point' then (request.payload ->> 'reorder_point')::numeric else p.reorder_point end
       where p.id = request.product_id
         and p.business_id = request.business_id
      returning p.id into applied;

      if applied is null then
        raise exception 'That product is no longer in this business.';
      end if;

    else
      update public.products p
         set active = false
       where p.id = request.product_id
         and p.business_id = request.business_id
      returning p.id into applied;

      if applied is null then
        raise exception 'That product is no longer in this business.';
      end if;
    end if;

    update public.change_requests
       set status = 'approved',
           decided_by = auth.uid(),
           decided_at = now(),
           note = decision_note
     where id = request.id;

    insert into public.audit_events (business_id, actor_id, action, subject, detail)
    values (
      request.business_id,
      auth.uid(),
      'change.approved',
      coalesce(request.product_id, applied)::text,
      jsonb_build_object(
        'kind', request.kind,
        'requested_by', request.requested_by,
        'request_id', request.id,
        'payload', request.payload
      )
    );
    return applied;
  end if;

  update public.change_requests
     set status = 'rejected',
         decided_by = auth.uid(),
         decided_at = now(),
         note = decision_note
   where id = request.id;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    request.business_id,
    auth.uid(),
    'change.rejected',
    coalesce(request.product_id::text, request.id::text),
    jsonb_build_object(
      'kind', request.kind,
      'requested_by', request.requested_by,
      'request_id', request.id,
      'note', decision_note
    )
  );
  return null;
end;
$$;

create function public.transfer_stock(
  product_id uuid,
  from_outlet uuid,
  to_outlet uuid,
  qty numeric,
  note text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  biz uuid;
  available numeric;
  transfer uuid := gen_random_uuid();
begin
  if qty is null or qty <= 0 then
    raise exception 'Move a positive quantity.';
  end if;
  if from_outlet = to_outlet then
    raise exception 'Choose two different outlets.';
  end if;

  select p.business_id into biz
    from public.products p
   where p.id = transfer_stock.product_id;

  if biz is null then
    raise exception 'That product does not exist.';
  end if;
  if not public.is_owner(biz) then
    raise exception 'Only an owner moves stock between outlets.';
  end if;
  if not exists (select 1 from public.outlets o where o.id = from_outlet and o.business_id = biz)
     or not exists (select 1 from public.outlets o where o.id = to_outlet and o.business_id = biz) then
    raise exception 'Both outlets must belong to this business.';
  end if;

  select coalesce(sum(m.qty), 0) into available
    from public.stock_movements m
   where m.product_id = transfer_stock.product_id
     and m.outlet_id = from_outlet;

  if available < qty then
    raise exception 'Only % at the source outlet.', available;
  end if;

  insert into public.stock_movements (
    business_id, outlet_id, product_id, kind, qty, note, transfer_id, created_by
  )
  values
    (biz, from_outlet, product_id, 'transfer_out', -qty, note, transfer, auth.uid()),
    (biz, to_outlet, product_id, 'transfer_in', qty, note, transfer, auth.uid());

  return transfer;
end;
$$;

create function public.set_member_active(membership_id uuid, make_active boolean)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  member public.memberships;
begin
  select * into member
    from public.memberships
   where id = membership_id
     for update;

  if not found then
    raise exception 'That member does not exist.';
  end if;
  if not public.is_owner(member.business_id) then
    raise exception 'Only an owner can change access.';
  end if;
  if member.role = 'owner' then
    raise exception 'Owners cannot remove another owner.';
  end if;

  update public.memberships
     set active = make_active
   where id = member.id;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    member.business_id,
    auth.uid(),
    case when make_active then 'member.activated' else 'member.deactivated' end,
    member.user_id::text,
    jsonb_build_object('role', member.role)
  );
end;
$$;

create function public.request_leave(business_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  owners integer;
  request_id uuid;
begin
  if not public.is_owner(request_leave.business_id) then
    raise exception 'Only an owner can leave a business.';
  end if;

  select count(*) into owners
    from public.memberships m
   where m.business_id = request_leave.business_id
     and m.role = 'owner'
     and m.active;

  if owners <= 1 then
    raise exception 'You are the only owner. Delete the business instead.';
  end if;

  if exists (
    select 1
      from public.leave_requests r
     where r.business_id = request_leave.business_id
       and r.user_id = auth.uid()
       and r.status = 'pending'
  ) then
    raise exception 'You have already asked to leave.';
  end if;

  insert into public.leave_requests (business_id, user_id)
  values (request_leave.business_id, auth.uid())
  returning id into request_id;

  insert into public.audit_events (business_id, actor_id, action, subject)
  values (
    request_leave.business_id,
    auth.uid(),
    'leave.requested',
    request_id::text
  );

  return request_id;
end;
$$;

create function public.delete_business(business_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  owners integer;
begin
  if not public.is_owner(delete_business.business_id) then
    raise exception 'Only an owner can delete this business.';
  end if;

  select count(*) into owners
    from public.memberships m
   where m.business_id = delete_business.business_id
     and m.role = 'owner'
     and m.active;

  if owners <> 1 then
    raise exception 'A business with more than one owner cannot be deleted. Ask the other owners to leave first.';
  end if;

  update public.businesses
     set deleted_at = now()
   where id = delete_business.business_id
     and deleted_at is null;

  update public.memberships
     set active = false
   where memberships.business_id = delete_business.business_id;

  insert into public.audit_events (business_id, actor_id, action, subject)
  values (
    delete_business.business_id,
    auth.uid(),
    'business.deleted',
    delete_business.business_id::text
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 9. The developer interface. Every function checks the table, writes the log
--    before it answers, and is the only way across tenants.
-- ---------------------------------------------------------------------------

create function public.admin_business_directory()
returns table (
  business_id uuid,
  name text,
  created_at timestamptz,
  deleted_at timestamptz,
  outlet_count bigint,
  owner_count bigint,
  employee_count bigint,
  owner_names text,
  outlet_names text,
  last_sale_at timestamptz
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_platform_admin() then
    raise exception 'Not a platform administrator.';
  end if;

  insert into public.audit_events (actor_id, action, subject)
  values (auth.uid(), 'admin.directory_viewed', null);

  return query
  select b.id,
         b.name,
         b.created_at,
         b.deleted_at,
         (select count(*) from public.outlets o where o.business_id = b.id),
         (select count(*) from public.memberships m where m.business_id = b.id and m.role = 'owner' and m.active),
         (select count(*) from public.memberships m where m.business_id = b.id and m.role = 'employee' and m.active),
         (
           select string_agg(p.full_name, ', ' order by p.full_name)
             from public.memberships m
             join public.profiles p on p.id = m.user_id
            where m.business_id = b.id
              and m.role = 'owner'
              and m.active
         ),
         (
           select string_agg(o.name, ', ' order by o.name)
             from public.outlets o
            where o.business_id = b.id
         ),
         (select max(s.sold_at) from public.sales s where s.business_id = b.id)
    from public.businesses b
   order by b.created_at desc;
end;
$$;

create function public.admin_leave_requests()
returns table (
  request_id uuid,
  business_id uuid,
  business_name text,
  user_id uuid,
  member_name text,
  requested_at timestamptz
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_platform_admin() then
    raise exception 'Not a platform administrator.';
  end if;

  insert into public.audit_events (actor_id, action, subject)
  values (auth.uid(), 'admin.leave_requests_viewed', null);

  return query
  select r.id,
         r.business_id,
         b.name,
         r.user_id,
         p.full_name,
         r.requested_at
    from public.leave_requests r
    join public.businesses b on b.id = r.business_id
    left join public.profiles p on p.id = r.user_id
   where r.status = 'pending'
   order by r.requested_at asc;
end;
$$;

create function public.admin_decide_leave(
  request_id uuid,
  approve boolean,
  decision_note text default null
)
returns public.request_status
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  request public.leave_requests;
  owners integer;
begin
  if not public.is_platform_admin() then
    raise exception 'Not a platform administrator.';
  end if;

  select * into request
    from public.leave_requests
   where id = request_id
     for update;

  if not found then
    raise exception 'That request does not exist.';
  end if;
  if request.status <> 'pending' then
    raise exception 'That request has already been decided.';
  end if;

  select count(*) into owners
    from public.memberships m
   where m.business_id = request.business_id
     and m.role = 'owner'
     and m.active;

  if approve then
    if owners <= 1 then
      raise exception 'That would leave the business without an owner.';
    end if;

    update public.memberships
       set active = false
     where business_id = request.business_id
       and user_id = request.user_id
       and role = 'owner';

    update public.leave_requests
       set status = 'approved',
           decided_by = auth.uid(),
           decided_at = now(),
           note = decision_note
     where id = request.id;

    insert into public.audit_events (business_id, actor_id, action, subject, detail)
    values (
      request.business_id,
      auth.uid(),
      'leave.approved',
      request.user_id::text,
      jsonb_build_object('note', decision_note)
    );
    return 'approved';
  end if;

  update public.leave_requests
     set status = 'rejected',
         decided_by = auth.uid(),
         decided_at = now(),
         note = decision_note
   where id = request.id;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    request.business_id,
    auth.uid(),
    'leave.rejected',
    request.user_id::text,
    jsonb_build_object('note', decision_note)
  );
  return 'rejected';
end;
$$;

-- ---------------------------------------------------------------------------
-- 10. Direct owner edits are still decisions worth recording, so the two
--     catalogue tables log their own changes.
-- ---------------------------------------------------------------------------

create function public.audit_product_change()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  changes jsonb := '{}'::jsonb;
begin
  if tg_op = 'INSERT' then
    insert into public.audit_events (business_id, actor_id, action, subject, detail)
    values (
      new.business_id,
      auth.uid(),
      'product.created',
      new.id::text,
      jsonb_build_object('name', new.name, 'sku', new.sku)
    );
    return new;
  end if;

  if new.name is distinct from old.name then
    changes := changes || jsonb_build_object('name', jsonb_build_array(old.name, new.name));
  end if;
  if new.sku is distinct from old.sku then
    changes := changes || jsonb_build_object('sku', jsonb_build_array(old.sku, new.sku));
  end if;
  if new.barcode is distinct from old.barcode then
    changes := changes || jsonb_build_object('barcode', jsonb_build_array(old.barcode, new.barcode));
  end if;
  if new.category is distinct from old.category then
    changes := changes || jsonb_build_object('category', jsonb_build_array(old.category, new.category));
  end if;
  if new.unit is distinct from old.unit then
    changes := changes || jsonb_build_object('unit', jsonb_build_array(old.unit, new.unit));
  end if;
  if new.cost_paise is distinct from old.cost_paise then
    changes := changes || jsonb_build_object('cost_paise', jsonb_build_array(old.cost_paise, new.cost_paise));
  end if;
  if new.price_paise is distinct from old.price_paise then
    changes := changes || jsonb_build_object('price_paise', jsonb_build_array(old.price_paise, new.price_paise));
  end if;
  if new.reorder_point is distinct from old.reorder_point then
    changes := changes || jsonb_build_object('reorder_point', jsonb_build_array(old.reorder_point, new.reorder_point));
  end if;
  if new.active is distinct from old.active then
    changes := changes || jsonb_build_object('active', jsonb_build_array(old.active, new.active));
  end if;

  if changes = '{}'::jsonb then
    return new;
  end if;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (new.business_id, auth.uid(), 'product.updated', new.id::text, changes);

  return new;
end;
$$;

create trigger products_audit
  after insert or update on public.products
  for each row execute function public.audit_product_change();

create function public.audit_outlet_change()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if tg_op = 'INSERT' then
    insert into public.audit_events (business_id, actor_id, action, subject, detail)
    values (
      new.business_id, auth.uid(), 'outlet.created', new.id::text,
      jsonb_build_object('name', new.name)
    );
    return new;
  end if;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    new.business_id,
    auth.uid(),
    'outlet.updated',
    new.id::text,
    jsonb_build_object('name', new.name, 'active', new.active)
  );
  return new;
end;
$$;

create trigger outlets_audit
  after insert or update on public.outlets
  for each row execute function public.audit_outlet_change();

-- ---------------------------------------------------------------------------
-- 11. Execute rights. A function is executable by PUBLIC unless revoked, so
--     this section is not optional.
-- ---------------------------------------------------------------------------

revoke execute on function public.create_business(text, text, text) from public, anon;
revoke execute on function public.redeem_business_key(text, text) from public, anon;
revoke execute on function public.my_join_requests() from public, anon;
revoke execute on function public.revoke_business_key(uuid) from public, anon;
revoke execute on function public.decide_join_request(uuid, boolean, text) from public, anon;
revoke execute on function public.request_product_change(uuid, public.change_kind, uuid, jsonb) from public, anon;
revoke execute on function public.decide_change_request(uuid, boolean, text) from public, anon;
revoke execute on function public.transfer_stock(uuid, uuid, uuid, numeric, text) from public, anon;
revoke execute on function public.set_member_active(uuid, boolean) from public, anon;
revoke execute on function public.request_leave(uuid) from public, anon;
revoke execute on function public.delete_business(uuid) from public, anon;
revoke execute on function public.admin_business_directory() from public, anon;
revoke execute on function public.admin_leave_requests() from public, anon;
revoke execute on function public.admin_decide_leave(uuid, boolean, text) from public, anon;

grant execute on function public.create_business(text, text, text) to authenticated;
grant execute on function public.redeem_business_key(text, text) to authenticated;
grant execute on function public.my_join_requests() to authenticated;
grant execute on function public.revoke_business_key(uuid) to authenticated;
grant execute on function public.decide_join_request(uuid, boolean, text) to authenticated;
grant execute on function public.request_product_change(uuid, public.change_kind, uuid, jsonb) to authenticated;
grant execute on function public.decide_change_request(uuid, boolean, text) to authenticated;
grant execute on function public.transfer_stock(uuid, uuid, uuid, numeric, text) to authenticated;
grant execute on function public.set_member_active(uuid, boolean) to authenticated;
grant execute on function public.request_leave(uuid) to authenticated;
grant execute on function public.delete_business(uuid) to authenticated;
grant execute on function public.admin_business_directory() to authenticated;
grant execute on function public.admin_leave_requests() to authenticated;
grant execute on function public.admin_decide_leave(uuid, boolean, text) to authenticated;
