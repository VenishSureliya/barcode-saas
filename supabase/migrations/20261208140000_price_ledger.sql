-- ---------------------------------------------------------------------------
-- Price ledger and one-transaction price changes.
--
--   1. `price_changes` records every move of a list price or a cost price.
--      A trigger on `products` writes it, so a product form, a catalogue
--      import and a bulk update are all logged by the same rule and no code
--      path can forget to log.
--   2. `bulk_update_prices` applies a percentage to list prices once, for an
--      owner, using the same rounding the client previewed.
--
-- The table has no stock or money of its own: it is a history of two numbers
-- on one product, so it can never disagree with the catalogue.
-- ---------------------------------------------------------------------------

create table public.price_changes (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  product_id uuid not null references public.products (id) on delete cascade,
  old_price_paise bigint not null,
  new_price_paise bigint not null,
  old_cost_paise bigint not null,
  new_cost_paise bigint not null,
  changed_by uuid references public.profiles (id) on delete set null default auth.uid(),
  changed_at timestamptz not null default now()
);

create index price_changes_business_time_idx
  on public.price_changes (business_id, changed_at desc);

alter table public.price_changes enable row level security;

create policy "members read price changes"
  on public.price_changes
  for select
  using (public.is_member(business_id));

-- ---------------------------------------------------------------------------
-- 1. The trigger. Only a real move is written: a save that touches the name
--    but leaves both prices alone must not produce an empty row.
-- ---------------------------------------------------------------------------

create function public.log_price_change()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.price_paise is distinct from old.price_paise
     or new.cost_paise is distinct from old.cost_paise then
    insert into public.price_changes (
      business_id,
      product_id,
      old_price_paise,
      new_price_paise,
      old_cost_paise,
      new_cost_paise,
      changed_by
    ) values (
      new.business_id,
      new.id,
      old.price_paise,
      new.price_paise,
      old.cost_paise,
      new.cost_paise,
      auth.uid()
    );
  end if;
  return new;
end;
$$;

create trigger products_log_price_change
  after update of price_paise, cost_paise on public.products
  for each row
  execute function public.log_price_change();

-- ---------------------------------------------------------------------------
-- 2. Bulk price change. The client previews with the same formula, so what an
--    owner approves is what is written.
-- ---------------------------------------------------------------------------

create function public.bulk_update_prices(
  p_business uuid,
  p_percent numeric,
  p_round_to bigint default 100,
  p_category text default null
)
returns bigint
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  updated bigint;
begin
  if not public.is_owner(p_business) then
    raise exception 'Only an owner can change prices.';
  end if;
  if p_percent is null or p_percent = 0 then
    raise exception 'Ask for a change other than zero.';
  end if;
  if p_percent < -90 or p_percent > 500 then
    raise exception 'A change must be between -90 and 500 percent.';
  end if;
  if p_round_to is null or p_round_to < 1 or p_round_to > 100000 then
    raise exception 'Round to between 1 paise and 1000 rupees.';
  end if;

  with target as (
    select id,
           price_paise,
           greatest(
             p_round_to,
             round(price_paise * (100 + p_percent) / 100 / p_round_to) * p_round_to
           )::bigint as next_price
      from public.products
     where business_id = p_business
       and active
       and (p_category is null or p_category = '' or category = p_category)
  )
  update public.products p
     set price_paise = t.next_price
    from target t
   where p.id = t.id
     and t.next_price <> t.price_paise;

  get diagnostics updated = row_count;
  return updated;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. Rights. The history is readable by members; only the trigger and the
--    owner function write it.
-- ---------------------------------------------------------------------------

revoke execute on function public.log_price_change() from public, anon;
revoke execute on function public.bulk_update_prices(uuid, numeric, bigint, text) from public, anon;

grant execute on function public.bulk_update_prices(uuid, numeric, bigint, text) to authenticated;
