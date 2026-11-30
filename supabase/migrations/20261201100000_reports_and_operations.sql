-- The reads and writes the screens need, beyond plain table access.
--
-- Three kinds of function live here:
--
--   1. Operations that touch several tables at once (`record_sale`,
--      `record_stock`). They check membership themselves, so a caller cannot
--      write a sale line into another business by guessing an id.
--   2. Aggregates (`business_summary`, `outlet_comparison`, ...). They are
--      SECURITY DEFINER because an employee may see business totals without
--      being able to read every colleague's individual sale row. Membership is
--      asserted once, at the top of each function.
--   3. The owner's activity feed, which joins the audit log to the people who
--      caused each entry.
--
-- Money stays integer paise. Quantities stay numeric because a shop sells
-- grams as well as pieces.

-- ---------------------------------------------------------------------------
-- 1. Recording stock and sales.
-- ---------------------------------------------------------------------------

create function public.record_stock(
  p_business uuid,
  p_outlet uuid,
  p_product uuid,
  p_kind public.movement_kind,
  p_qty numeric,
  p_unit_cost bigint default null,
  p_note text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  movement_id uuid;
begin
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;
  if p_qty is null or p_qty = 0 then
    raise exception 'Enter a quantity.';
  end if;
  -- Sales and transfers have their own paths; they keep their own invariants.
  if p_kind::text in ('sale', 'transfer_out', 'transfer_in') then
    raise exception 'Record that through a sale or a transfer.';
  end if;
  if not exists (
    select 1 from public.outlets o
     where o.id = p_outlet and o.business_id = p_business
  ) then
    raise exception 'That outlet is not in this business.';
  end if;
  if not exists (
    select 1 from public.products p
     where p.id = p_product and p.business_id = p_business
  ) then
    raise exception 'That product is not in this business.';
  end if;

  insert into public.stock_movements (
    business_id, outlet_id, product_id, kind, qty, unit_cost_paise, note, created_by
  )
  values (
    p_business, p_outlet, p_product, p_kind, p_qty, p_unit_cost, p_note, auth.uid()
  )
  returning id into movement_id;

  return movement_id;
end;
$$;

create function public.record_sale(
  p_business uuid,
  p_outlet uuid,
  p_lines jsonb,
  p_payment_method text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  sale_id uuid;
  line jsonb;
  line_product uuid;
  line_qty numeric;
  line_price bigint;
  line_cost bigint;
  line_price_override bigint;
  total bigint := 0;
begin
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;
  if p_lines is null
     or jsonb_typeof(p_lines) <> 'array'
     or jsonb_array_length(p_lines) = 0 then
    raise exception 'Add at least one item to the sale.';
  end if;
  if not exists (
    select 1 from public.outlets o
     where o.id = p_outlet and o.business_id = p_business
  ) then
    raise exception 'That outlet is not in this business.';
  end if;

  insert into public.sales (business_id, outlet_id, total_paise, payment_method, created_by)
  values (p_business, p_outlet, 0, p_payment_method, auth.uid())
  returning id into sale_id;

  for line in select * from jsonb_array_elements(p_lines)
  loop
    line_product := (line ->> 'product_id')::uuid;
    line_qty := (line ->> 'qty')::numeric;

    if line_product is null or line_qty is null or line_qty <= 0 then
      raise exception 'Every line needs a product and a positive quantity.';
    end if;

    select p.price_paise, p.cost_paise
      into line_price, line_cost
      from public.products p
     where p.id = line_product
       and p.business_id = p_business;

    if not found then
      raise exception 'A product in this sale is not in this business.';
    end if;

    line_price_override := (line ->> 'unit_price_paise')::bigint;
    if line_price_override is not null then
      line_price := line_price_override;
    end if;

    insert into public.sale_items (
      sale_id, product_id, qty, unit_price_paise, unit_cost_paise
    )
    values (sale_id, line_product, line_qty, line_price, line_cost);

    insert into public.stock_movements (
      business_id, outlet_id, product_id, kind, qty, unit_cost_paise, note, created_by
    )
    values (
      p_business, p_outlet, line_product, 'sale', -line_qty, line_cost, 'Sale', auth.uid()
    );

    total := total + round(line_price * line_qty)::bigint;
  end loop;

  update public.sales set total_paise = total where id = sale_id;

  return sale_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. Aggregates.
-- ---------------------------------------------------------------------------

create function public.business_summary(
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
         (select count(*) from product_totals where qty <= reorder_point)::bigint,
         (select count(*) from public.outlets o
           where o.business_id = p_business and o.active)::bigint,
         (select count(*) from public.products p
           where p.business_id = p_business and p.active)::bigint;
end;
$$;

create function public.my_sales_summary(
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

create function public.sales_trend(p_business uuid, p_weeks integer default 12)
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
     and date_trunc('week', s.sold_at) = weeks.week_start
   group by weeks.week_start
   order by weeks.week_start;
end;
$$;

create function public.outlet_comparison(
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

create function public.outlet_top_items(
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

-- ---------------------------------------------------------------------------
-- 3. The owner's activity feed: decisions, sales and stock, with names.
-- ---------------------------------------------------------------------------

create function public.business_activity(p_business uuid, p_limit integer default 40)
returns table (
  occurred_at timestamptz,
  actor_name text,
  action text,
  detail jsonb
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_owner(p_business) then
    raise exception 'Only an owner can read the activity feed.';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 200 then
    raise exception 'Ask for between 1 and 200 entries.';
  end if;

  return query
  select feed.occurred_at, feed.actor_name, feed.action, feed.detail
    from (
      select e.created_at as occurred_at,
             coalesce(pr.full_name, 'Developer') as actor_name,
             e.action,
             e.detail
        from public.audit_events e
        left join public.profiles pr on pr.id = e.actor_id
       where e.business_id = p_business
      union all
      select s.sold_at,
             coalesce(pr.full_name, 'Unknown'),
             'sale.recorded',
             jsonb_build_object(
               'sale_id', s.id,
               'outlet_id', s.outlet_id,
               'total_paise', s.total_paise
             )
        from public.sales s
        left join public.profiles pr on pr.id = s.created_by
       where s.business_id = p_business
      union all
      select m.created_at,
             coalesce(pr.full_name, 'Unknown'),
             'stock.' || m.kind::text,
             jsonb_build_object(
               'movement_id', m.id,
               'outlet_id', m.outlet_id,
               'product_id', m.product_id,
               'qty', m.qty
             )
        from public.stock_movements m
        left join public.profiles pr on pr.id = m.created_by
       where m.business_id = p_business
         and m.kind::text <> 'sale'
    ) as feed
   order by feed.occurred_at desc
   limit p_limit;
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Rights. A function is executable by PUBLIC unless revoked.
-- ---------------------------------------------------------------------------

revoke execute on function public.record_stock(uuid, uuid, uuid, public.movement_kind, numeric, bigint, text) from public, anon;
revoke execute on function public.record_sale(uuid, uuid, jsonb, text) from public, anon;
revoke execute on function public.business_summary(uuid, timestamptz, timestamptz) from public, anon;
revoke execute on function public.my_sales_summary(uuid, timestamptz, timestamptz) from public, anon;
revoke execute on function public.sales_trend(uuid, integer) from public, anon;
revoke execute on function public.outlet_comparison(uuid, timestamptz, timestamptz) from public, anon;
revoke execute on function public.outlet_top_items(uuid, timestamptz, timestamptz, integer) from public, anon;
revoke execute on function public.business_activity(uuid, integer) from public, anon;

grant execute on function public.record_stock(uuid, uuid, uuid, public.movement_kind, numeric, bigint, text) to authenticated;
grant execute on function public.record_sale(uuid, uuid, jsonb, text) to authenticated;
grant execute on function public.business_summary(uuid, timestamptz, timestamptz) to authenticated;
grant execute on function public.my_sales_summary(uuid, timestamptz, timestamptz) to authenticated;
grant execute on function public.sales_trend(uuid, integer) to authenticated;
grant execute on function public.outlet_comparison(uuid, timestamptz, timestamptz) to authenticated;
grant execute on function public.outlet_top_items(uuid, timestamptz, timestamptz, integer) to authenticated;
grant execute on function public.business_activity(uuid, integer) to authenticated;
