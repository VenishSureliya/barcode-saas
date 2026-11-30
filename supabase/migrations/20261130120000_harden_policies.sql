-- Second pass over the policies, after a line-by-line review.
--
-- What the first pass allowed that it should not:
--
--   1. A stock movement or sale line could name a product from another shop.
--      The row still carried the caller's org, so it did not leak today, but it
--      made the ledger's shape a lie and would leak the moment a view, join or
--      future policy trusted `product_id` alone.
--   2. An owner could rewrite a profile's primary key or move it to another
--      org: the policy checked the row's org but the grant allowed every
--      column.
--   3. A manager could insert a profile directly, including one with the
--      `owner` role. Profiles are only ever created by `create_org` and
--      `claim_invite`, which are security definer.
--   4. An invite code was 32 bits of hex, and update/delete on `invites` were
--      granted but not policed.
--
-- Column grants are the second half of RLS: a column that must not change is
-- refused by Postgres before a policy is even consulted.

-- 1. Ledger rows must point at a product in the caller's own shop.

drop policy movements_insert on public.stock_movements;

create policy movements_insert on public.stock_movements
  for insert to authenticated
  with check (
    org_id = public.current_org_id()
    and created_by = auth.uid()
    and exists (
      select 1
        from public.products p
       where p.id = stock_movements.product_id
         and p.org_id = public.current_org_id()
    )
  );

drop policy sale_items_insert on public.sale_items;

create policy sale_items_insert on public.sale_items
  for insert to authenticated
  with check (
    exists (
      select 1
        from public.sales s
       where s.id = sale_items.sale_id
         and s.org_id = public.current_org_id()
    )
    and exists (
      select 1
        from public.products p
       where p.id = sale_items.product_id
         and p.org_id = public.current_org_id()
    )
  );

-- 2. Profiles: no direct insert, and only the three editable columns.

drop policy profiles_insert on public.profiles;
revoke insert on public.profiles from authenticated;

drop policy profiles_update on public.profiles;

create policy profiles_update on public.profiles
  for update to authenticated
  using (org_id = public.current_org_id() and public.my_role() = 'owner')
  with check (org_id = public.current_org_id());

revoke update on public.profiles from authenticated;
grant update (full_name, role, active) on public.profiles to authenticated;

-- 3. The same rule everywhere else: the row may change, its identity may not.

revoke update on public.products from authenticated;
grant update (
  sku,
  barcode,
  name,
  category,
  unit,
  cost_paise,
  price_paise,
  reorder_point,
  active
) on public.products to authenticated;

revoke update on public.orgs from authenticated;
grant update (name, currency) on public.orgs to authenticated;

-- Invites are created and read; `used_at`/`used_by` are written only by
-- claim_invite, which is security definer.
revoke update, delete on public.invites from authenticated;

-- 4. A new code carries 48 bits instead of 32, and keeps the 8-character form
--    only for rows that already exist.
alter table public.invites
  alter column code
  set default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12));
