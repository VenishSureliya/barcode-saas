-- A product with no reorder point is not low on stock.
--
-- `reorder_point` defaults to zero, which means "no threshold set". The
-- dashboard's low-stock count treated zero as a threshold, so every product
-- added with its default counted as low before anyone could record its stock.
-- The outlet comparison and the client already required a point above zero;
-- this brings the summary in line with them.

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
