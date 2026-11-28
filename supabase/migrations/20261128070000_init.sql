-- Stockly - initial schema.
--
-- Two rules shape this file:
--   1. Stock is derived from an append-only ledger (`stock_movements`), never stored
--      as a mutable number. Two employees scanning at once cannot overwrite each other.
--   2. Every row belongs to one org, and Row Level Security decides what a signed-in
--      employee can see. The publishable key in the app is public; these policies are
--      the only thing between it and the data.

create type public.member_role as enum ('owner', 'manager', 'staff');
create type public.movement_kind as enum ('purchase', 'sale', 'return', 'adjustment', 'waste');

-- The customer. One row for the shop.
create table public.orgs (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  currency text not null default 'INR',
  created_at timestamptz not null default now()
);

-- An employee. `id` is the auth user, so deleting the login removes access.
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  org_id uuid not null references public.orgs (id) on delete cascade,
  full_name text not null,
  role public.member_role not null default 'staff',
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.orgs (id) on delete cascade,
  sku text not null,
  barcode text,
  name text not null,
  category text,
  unit text not null default 'pc',
  -- Money is integer paise. Floats lose a rupee after enough sums.
  cost_paise bigint not null default 0 check (cost_paise >= 0),
  price_paise bigint not null default 0 check (price_paise >= 0),
  reorder_point numeric(12, 3) not null default 0 check (reorder_point >= 0),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (org_id, sku)
);

create unique index products_barcode_idx on public.products (org_id, barcode)
  where barcode is not null;

create table public.stock_movements (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.orgs (id) on delete cascade,
  product_id uuid not null references public.products (id) on delete cascade,
  kind public.movement_kind not null,
  -- Positive brings stock in, negative takes it out.
  qty numeric(12, 3) not null check (qty <> 0),
  unit_cost_paise bigint check (unit_cost_paise >= 0),
  note text,
  created_by uuid references public.profiles (id) default auth.uid(),
  created_at timestamptz not null default now()
);

create index stock_movements_org_idx
  on public.stock_movements (org_id, created_at desc);
create index stock_movements_product_idx
  on public.stock_movements (product_id, created_at desc);

create table public.sales (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.orgs (id) on delete cascade,
  total_paise bigint not null check (total_paise >= 0),
  payment_method text,
  sold_at timestamptz not null default now(),
  created_by uuid references public.profiles (id) default auth.uid()
);

create index sales_org_idx on public.sales (org_id, sold_at desc);

create table public.sale_items (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null references public.sales (id) on delete cascade,
  product_id uuid not null references public.products (id),
  qty numeric(12, 3) not null check (qty > 0),
  unit_price_paise bigint not null check (unit_price_paise >= 0)
);

create index sale_items_sale_idx on public.sale_items (sale_id);

create table public.suppliers (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.orgs (id) on delete cascade,
  name text not null,
  phone text,
  email text,
  created_at timestamptz not null default now()
);

-- Stock on hand per product. A view, not a column, so it cannot drift.
-- security_invoker keeps the caller's RLS instead of the view owner's.
create view public.product_stock with (security_invoker = true) as
select
  p.id as product_id,
  p.org_id,
  coalesce(sum(m.qty), 0)::numeric(12, 3) as qty_on_hand,
  max(m.created_at) as last_movement_at
from public.products p
left join public.stock_movements m on m.product_id = p.id
group by p.id;

-- Keeps the free project awake. One row, read-only, no business data.
create table public.heartbeat (
  id boolean primary key default true check (id),
  pinged_at timestamptz not null default now()
);

insert into public.heartbeat default values;

-- Helpers. SECURITY DEFINER so a policy can read `profiles` without
-- re-entering the RLS of `profiles` (which would recurse forever).
create function public.current_org_id() returns uuid
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select org_id from public.profiles where id = auth.uid() and active
$$;

create function public.my_role() returns public.member_role
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select role from public.profiles where id = auth.uid() and active
$$;

revoke execute on function public.current_org_id() from public, anon;
revoke execute on function public.my_role() from public, anon;
grant execute on function public.current_org_id() to authenticated;
grant execute on function public.my_role() to authenticated;

-- Row Level Security.
alter table public.orgs enable row level security;
alter table public.profiles enable row level security;
alter table public.products enable row level security;
alter table public.stock_movements enable row level security;
alter table public.sales enable row level security;
alter table public.sale_items enable row level security;
alter table public.suppliers enable row level security;
alter table public.heartbeat enable row level security;

create policy orgs_read on public.orgs
  for select to authenticated
  using (id = public.current_org_id());

create policy orgs_update on public.orgs
  for update to authenticated
  using (id = public.current_org_id() and public.my_role() = 'owner')
  with check (id = public.current_org_id());

create policy profiles_read on public.profiles
  for select to authenticated
  using (org_id = public.current_org_id());

create policy profiles_insert on public.profiles
  for insert to authenticated
  with check (
    org_id = public.current_org_id()
    and public.my_role() in ('owner', 'manager')
  );

create policy profiles_update on public.profiles
  for update to authenticated
  using (org_id = public.current_org_id() and public.my_role() = 'owner')
  with check (org_id = public.current_org_id());

create policy products_read on public.products
  for select to authenticated
  using (org_id = public.current_org_id());

create policy products_insert on public.products
  for insert to authenticated
  with check (
    org_id = public.current_org_id()
    and public.my_role() in ('owner', 'manager')
  );

create policy products_update on public.products
  for update to authenticated
  using (org_id = public.current_org_id() and public.my_role() in ('owner', 'manager'))
  with check (org_id = public.current_org_id());

-- Append-only: staff scan, and nobody rewrites history.
create policy movements_read on public.stock_movements
  for select to authenticated
  using (org_id = public.current_org_id());

create policy movements_insert on public.stock_movements
  for insert to authenticated
  with check (
    org_id = public.current_org_id()
    and created_by = auth.uid()
  );

create policy sales_read on public.sales
  for select to authenticated
  using (org_id = public.current_org_id());

create policy sales_insert on public.sales
  for insert to authenticated
  with check (
    org_id = public.current_org_id()
    and created_by = auth.uid()
  );

create policy sale_items_read on public.sale_items
  for select to authenticated
  using (
    exists (
      select 1 from public.sales s
      where s.id = sale_items.sale_id and s.org_id = public.current_org_id()
    )
  );

create policy sale_items_insert on public.sale_items
  for insert to authenticated
  with check (
    exists (
      select 1 from public.sales s
      where s.id = sale_items.sale_id and s.org_id = public.current_org_id()
    )
  );

create policy suppliers_read on public.suppliers
  for select to authenticated
  using (org_id = public.current_org_id());

create policy suppliers_write on public.suppliers
  for all to authenticated
  using (org_id = public.current_org_id() and public.my_role() in ('owner', 'manager'))
  with check (org_id = public.current_org_id());

-- The keep-alive ping runs unauthenticated with the publishable key.
create policy heartbeat_read on public.heartbeat
  for select to anon, authenticated
  using (true);

-- Table privileges. RLS filters rows; without these grants the API answers
-- "permission denied" before any policy is consulted.
grant usage on schema public to anon, authenticated;
grant select on public.heartbeat to anon;
grant select on public.orgs, public.profiles, public.products, public.stock_movements,
  public.sales, public.sale_items, public.suppliers, public.product_stock
  to authenticated;
grant insert, update on public.orgs to authenticated;
grant insert, update on public.profiles to authenticated;
grant insert, update on public.products to authenticated;
grant insert on public.stock_movements to authenticated;
grant insert on public.sales to authenticated;
grant insert on public.sale_items to authenticated;
grant insert, update, delete on public.suppliers to authenticated;
