-- ---------------------------------------------------------------------------
-- Reports depth: what the shelves are worth and what has stopped moving.
--
--   1. `product_last_sale` answers one question per product: when did it last
--      sell anywhere in the business? The client compares that with today and
--      the stock it already has, so no dead-stock rule lives in SQL.
--   2. `movement_summary` folds the ledger into four numbers per outlet for
--      the selected period: what came in, what went out, what sold and what
--      was damaged. The ledger screen still shows the rows behind them.
--
-- Both are security definer with a membership check, like the other reports,
-- because they read the whole business rather than the caller's rows.
-- ---------------------------------------------------------------------------

create function public.product_last_sale(p_business uuid)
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
   group by si.product_id;
end;
$$;

create function public.movement_summary(
  p_business uuid,
  p_since timestamptz,
  p_until timestamptz
)
returns table (
  outlet_id uuid,
  outlet_name text,
  in_qty numeric,
  out_qty numeric,
  sold_qty numeric,
  damaged_qty numeric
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
  select o.id,
         o.name,
         coalesce(m.in_qty, 0)::numeric,
         coalesce(m.out_qty, 0)::numeric,
         coalesce(m.sold_qty, 0)::numeric,
         coalesce(m.damaged_qty, 0)::numeric
    from public.outlets o
    left join (
      select sm.outlet_id,
             sum(case when sm.qty > 0 and sm.kind <> 'sale' then sm.qty else 0 end) as in_qty,
             sum(case when sm.qty < 0 and sm.kind not in ('sale', 'waste') then -sm.qty else 0 end) as out_qty,
             sum(case when sm.kind = 'sale' and sm.qty < 0 then -sm.qty else 0 end) as sold_qty,
             sum(case when sm.kind = 'waste' and sm.qty < 0 then -sm.qty else 0 end) as damaged_qty
        from public.stock_movements sm
       where sm.business_id = p_business
         and sm.created_at >= p_since
         and sm.created_at < p_until
       group by sm.outlet_id
    ) m on m.outlet_id = o.id
   where o.business_id = p_business
   order by o.name;
end;
$$;

-- ---------------------------------------------------------------------------
-- Rights. A function is executable by PUBLIC unless revoked.
-- ---------------------------------------------------------------------------

revoke execute on function public.product_last_sale(uuid) from public, anon;
revoke execute on function public.movement_summary(uuid, timestamptz, timestamptz) from public, anon;

grant execute on function public.product_last_sale(uuid) to authenticated;
grant execute on function public.movement_summary(uuid, timestamptz, timestamptz) to authenticated;
