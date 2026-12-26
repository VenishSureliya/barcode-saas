-- Cancelling a sale: the bill stays in history marked cancelled, its stock
-- goes back to the shelf as a return movement, reports stop counting it, and
-- the cancellation is written to the audit log (which feeds business_activity
-- and the dashboard's sale activity).

alter table public.sales
  add column cancelled_at timestamptz,
  add column cancelled_by uuid references public.profiles (id),
  add constraint sales_cancelled_pair_check
    check ((cancelled_at is null) = (cancelled_by is null));

create index sales_cancelled_idx
  on public.sales (business_id, cancelled_at desc)
  where cancelled_at is not null;

create function public.cancel_sale(p_sale uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  sale_row public.sales;
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;

  select * into sale_row
    from public.sales
   where id = p_sale
   for update;

  if not found or not public.is_member(sale_row.business_id) then
    raise exception 'That sale was not found.';
  end if;

  if not (public.is_owner(sale_row.business_id) or sale_row.created_by = auth.uid()) then
    raise exception 'Only an owner or the seller can cancel this sale.';
  end if;

  if sale_row.cancelled_at is not null then
    raise exception 'This sale is already cancelled.';
  end if;

  insert into public.stock_movements (
    business_id, outlet_id, product_id, kind, qty, unit_cost_paise, note, created_by
  )
  select sale_row.business_id,
         sale_row.outlet_id,
         si.product_id,
         'return',
         si.qty,
         si.unit_cost_paise,
         'Sale cancelled',
         auth.uid()
    from public.sale_items si
   where si.sale_id = p_sale;

  update public.sales
     set cancelled_at = now(),
         cancelled_by = auth.uid()
   where id = p_sale;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    sale_row.business_id,
    auth.uid(),
    'sale.cancelled',
    p_sale::text,
    jsonb_build_object(
      'sale_id', p_sale,
      'outlet_id', sale_row.outlet_id,
      'total_paise', sale_row.total_paise,
      'seller_id', sale_row.created_by
    )
  );
end;
$$;

revoke execute on function public.cancel_sale(uuid) from public, anon;
grant execute on function public.cancel_sale(uuid) to authenticated;

-- Reports and totals stop counting a cancelled sale.

create or replace function public.business_summary(
  p_business uuid,
  p_since timestamptz,
  p_until timestamptz
)
returns table (
  revenue_paise bigint,
  cogs_paise bigint,
  profit_paise bigint,
  sale_count bigint,
  items_sold numeric,
  stock_value_paise bigint,
  low_stock_count bigint,
  outlet_count bigint,
  product_count bigint
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;

  return query
  with period_sales as (
    select s.id, s.total_paise
      from public.sales s
     where s.business_id = p_business
       and s.cancelled_at is null
       and s.sold_at >= p_since
       and s.sold_at < p_until
  ),
  period_lines as (
    select si.qty, si.unit_cost_paise
      from public.sale_items si
      join period_sales ps on ps.id = si.sale_id
  ),
  stock_by_place as (
    select m.product_id,
           m.outlet_id,
           sum(m.qty) as qty
      from public.stock_movements m
     where m.business_id = p_business
     group by m.product_id, m.outlet_id
  ),
  stock_value as (
    select coalesce(sum(greatest(sp.qty, 0) * p.cost_paise), 0)::bigint as value
      from stock_by_place sp
      join public.products p on p.id = sp.product_id
     where p.business_id = p_business
  ),
  product_totals as (
    select p.id,
           p.reorder_point,
           coalesce(sum(sp.qty), 0) as qty
      from public.products p
      left join stock_by_place sp on sp.product_id = p.id
     where p.business_id = p_business
       and p.active
     group by p.id, p.reorder_point
  )
  select coalesce((select sum(total_paise) from period_sales), 0)::bigint,
         coalesce((select sum(qty * unit_cost_paise) from period_lines), 0)::bigint,
         coalesce(
           (select sum(total_paise) from period_sales)
           - (select sum(qty * unit_cost_paise) from period_lines),
           0
         )::bigint,
         (select count(*) from period_sales)::bigint,
         coalesce((select sum(qty) from period_lines), 0)::numeric,
         (select value from stock_value),
         (select count(*) from product_totals
           where reorder_point > 0 and qty <= reorder_point)::bigint,
         (select count(*) from public.outlets o
           where o.business_id = p_business and o.active)::bigint,
         (select count(*) from public.products p
           where p.business_id = p_business and p.active)::bigint;
end;
$$;

create or replace function public.my_sales_summary(
  p_business uuid,
  p_since timestamptz,
  p_until timestamptz
)
returns table (
  revenue_paise bigint,
  cogs_paise bigint,
  profit_paise bigint,
  sale_count bigint,
  items_sold numeric
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;

  return query
  with period_sales as (
    select s.id, s.total_paise
      from public.sales s
     where s.business_id = p_business
       and s.created_by = auth.uid()
       and s.cancelled_at is null
       and s.sold_at >= p_since
       and s.sold_at < p_until
  ),
  period_lines as (
    select si.qty, si.unit_cost_paise
      from public.sale_items si
      join period_sales ps on ps.id = si.sale_id
  )
  select coalesce((select sum(total_paise) from period_sales), 0)::bigint,
         coalesce((select sum(qty * unit_cost_paise) from period_lines), 0)::bigint,
         coalesce(
           (select sum(total_paise) from period_sales)
           - (select sum(qty * unit_cost_paise) from period_lines),
           0
         )::bigint,
         (select count(*) from period_sales)::bigint,
         coalesce((select sum(qty) from period_lines), 0)::numeric;
end;
$$;

create or replace function public.sales_trend(p_business uuid, p_weeks integer default 12)
returns table (week_start date, revenue_paise bigint)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;
  if p_weeks is null or p_weeks < 1 or p_weeks > 104 then
    raise exception 'Ask for between 1 and 104 weeks.';
  end if;

  return query
  select weeks.week_start::date,
         coalesce(sum(s.total_paise), 0)::bigint
    from generate_series(
           date_trunc('week', now()) - make_interval(weeks => p_weeks - 1),
           date_trunc('week', now()),
           interval '1 week'
         ) as weeks(week_start)
    left join public.sales s
      on s.business_id = p_business
     and s.cancelled_at is null
     and date_trunc('week', s.sold_at) = weeks.week_start
   group by weeks.week_start
   order by weeks.week_start;
end;
$$;

create or replace function public.outlet_comparison(
  p_business uuid,
  p_since timestamptz,
  p_until timestamptz
)
returns table (
  outlet_id uuid,
  outlet_name text,
  revenue_paise bigint,
  sale_count bigint,
  items_sold numeric,
  cogs_paise bigint,
  gross_margin_paise bigint,
  stock_value_paise bigint,
  low_stock_count bigint
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;

  return query
  with sales_at as (
    select s.outlet_id,
           sum(s.total_paise) as revenue,
           count(*) as sale_count
      from public.sales s
     where s.business_id = p_business
       and s.cancelled_at is null
       and s.sold_at >= p_since
       and s.sold_at < p_until
     group by s.outlet_id
  ),
  lines_at as (
    select s.outlet_id,
           sum(si.qty) as items,
           sum(si.qty * si.unit_cost_paise) as cogs
      from public.sale_items si
      join public.sales s on s.id = si.sale_id
     where s.business_id = p_business
       and s.cancelled_at is null
       and s.sold_at >= p_since
       and s.sold_at < p_until
     group by s.outlet_id
  ),
  stock_at as (
    select m.outlet_id,
           m.product_id,
           sum(m.qty) as qty
      from public.stock_movements m
     where m.business_id = p_business
     group by m.outlet_id, m.product_id
  )
  select o.id,
         o.name,
         coalesce(sa.revenue, 0)::bigint,
         coalesce(sa.sale_count, 0)::bigint,
         coalesce(la.items, 0)::numeric,
         coalesce(la.cogs, 0)::bigint,
         (coalesce(sa.revenue, 0) - coalesce(la.cogs, 0))::bigint,
         coalesce((
           select sum(greatest(st.qty, 0) * p.cost_paise)
             from stock_at st
             join public.products p on p.id = st.product_id
            where st.outlet_id = o.id
         ), 0)::bigint,
         (
           select count(*)
             from stock_at st
             join public.products p on p.id = st.product_id
            where st.outlet_id = o.id
              and p.active
              and p.reorder_point > 0
              and st.qty <= p.reorder_point
         )::bigint
    from public.outlets o
    left join sales_at sa on sa.outlet_id = o.id
    left join lines_at la on la.outlet_id = o.id
   where o.business_id = p_business
   order by o.name;
end;
$$;

create or replace function public.outlet_top_items(
  p_business uuid,
  p_since timestamptz,
  p_until timestamptz,
  p_limit integer default 5
)
returns table (
  outlet_id uuid,
  product_id uuid,
  product_name text,
  qty numeric,
  revenue_paise bigint
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 50 then
    raise exception 'Ask for between 1 and 50 items.';
  end if;

  return query
  with sold as (
    select s.outlet_id,
           si.product_id,
           sum(si.qty) as qty,
           sum(round(si.unit_price_paise * si.qty))::bigint as revenue
      from public.sale_items si
      join public.sales s on s.id = si.sale_id
     where s.business_id = p_business
       and s.cancelled_at is null
       and s.sold_at >= p_since
       and s.sold_at < p_until
     group by s.outlet_id, si.product_id
  ),
  ranked as (
    select sold.*,
           row_number() over (partition by sold.outlet_id order by sold.qty desc) as rn
      from sold
  )
  select r.outlet_id,
         r.product_id,
         p.name,
         r.qty,
         r.revenue
    from ranked r
    join public.products p on p.id = r.product_id
   where r.rn <= p_limit
   order by r.outlet_id, r.rn;
end;
$$;

create or replace function public.product_last_sale(p_business uuid)
returns table (product_id uuid, last_sold_at timestamptz)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;

  return query
  select si.product_id,
         max(s.sold_at) as last_sold_at
    from public.sale_items si
    join public.sales s on s.id = si.sale_id
   where s.business_id = p_business
     and s.cancelled_at is null
   group by si.product_id;
end;
$$;

create or replace function public.sales_series(
  p_business uuid,
  p_since timestamptz,
  p_until timestamptz,
  p_bucket text
)
returns table (
  bucket_start timestamptz,
  revenue_paise bigint,
  sale_count bigint,
  items_sold numeric
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  step interval;
begin
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;

  if p_bucket = 'hour' then
    step := interval '1 hour';
  elsif p_bucket = 'day' then
    step := interval '1 day';
  else
    raise exception 'The bucket must be hour or day.';
  end if;

  if p_since is null or p_until is null or p_until <= p_since then
    raise exception 'Ask for a valid time window.';
  end if;

  if p_until - p_since > step * 400 then
    raise exception 'Ask for at most 400 buckets.';
  end if;

  return query
  with buckets as (
    select series.bucket_start
      from generate_series(
             p_since,
             p_until - interval '1 second',
             step
           ) as series(bucket_start)
  ),
  period_sales as (
    select s.id,
           s.sold_at,
           s.total_paise,
           coalesce(sum(si.qty), 0) as items
      from public.sales s
      left join public.sale_items si on si.sale_id = s.id
     where s.business_id = p_business
       and s.cancelled_at is null
       and s.sold_at >= p_since
       and s.sold_at < p_until
     group by s.id, s.sold_at, s.total_paise
  )
  select b.bucket_start,
         coalesce(sum(ps.total_paise), 0)::bigint,
         count(ps.id)::bigint,
         coalesce(sum(ps.items), 0)::numeric
    from buckets b
    left join period_sales ps
      on ps.sold_at >= b.bucket_start
     and ps.sold_at < b.bucket_start + step
   group by b.bucket_start
   order by b.bucket_start;
end;
$$;

-- Sale activity carries both the sale event and, when cancelled, the
-- cancellation event at the moment it happened. Employees still see only
-- their own sales and the cancellations on them.
drop function public.recent_sales(uuid, integer);

create function public.recent_sales(
  p_business uuid,
  p_limit integer default 8
)
returns table (
  sale_id uuid,
  event_kind text,
  occurred_at timestamptz,
  sold_at timestamptz,
  actor_name text,
  seller_name text,
  outlet_name text,
  total_paise bigint,
  items numeric,
  item_names text[]
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  is_owner boolean;
begin
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;

  if p_limit is null or p_limit < 1 or p_limit > 50 then
    raise exception 'Ask for between 1 and 50 sales.';
  end if;

  is_owner := public.is_owner(p_business);

  return query
  with visible_sales as (
    select s.id,
           s.sold_at,
           s.cancelled_at,
           s.cancelled_by,
           s.created_by,
           s.outlet_id,
           s.total_paise
      from public.sales s
     where s.business_id = p_business
       and (is_owner or s.created_by = auth.uid())
  ),
  events as (
    select vs.id as sale_id,
           'sale'::text as event_kind,
           vs.sold_at as occurred_at,
           vs.sold_at as sold_at,
           vs.created_by as actor_id,
           vs.created_by as seller_id,
           vs.outlet_id,
           vs.total_paise
      from visible_sales vs
    union all
    select vs.id,
           'cancelled',
           vs.cancelled_at,
           vs.sold_at,
           coalesce(vs.cancelled_by, vs.created_by),
           vs.created_by,
           vs.outlet_id,
           vs.total_paise
      from visible_sales vs
     where vs.cancelled_at is not null
  )
  select e.sale_id,
         e.event_kind,
         e.occurred_at,
         e.sold_at,
         coalesce(actor.full_name, 'Unknown') as actor_name,
         coalesce(seller.full_name, 'Unknown') as seller_name,
         coalesce(o.name, 'Unknown outlet') as outlet_name,
         e.total_paise,
         coalesce((
           select sum(si.qty)
             from public.sale_items si
            where si.sale_id = e.sale_id
         ), 0)::numeric as items,
         coalesce((
           select array_agg(distinct p.name order by p.name)
             from public.sale_items si
             join public.products p on p.id = si.product_id
            where si.sale_id = e.sale_id
         ), '{}'::text[]) as item_names
    from events e
    left join public.profiles actor on actor.id = e.actor_id
    left join public.profiles seller on seller.id = e.seller_id
    left join public.outlets o on o.id = e.outlet_id
   order by e.occurred_at desc, e.event_kind asc
   limit p_limit;
end;
$$;

revoke execute on function public.recent_sales(uuid, integer) from public, anon;
grant execute on function public.recent_sales(uuid, integer) to authenticated;
