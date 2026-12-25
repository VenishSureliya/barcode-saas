-- The dashboard's four reads: a summary for Today / Week / Month, a revenue
-- series for the same three windows, and the latest sales with the products
-- they carried. The aggregates are SECURITY DEFINER because an employee reads
-- the business totals without being able to read every colleague's sale row;
-- the recent-sales list applies the same rule in SQL (owner sees all, an
-- employee only their own).

create function public.sales_series(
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

create function public.recent_sales(
  p_business uuid,
  p_limit integer default 8
)
returns table (
  sale_id uuid,
  sold_at timestamptz,
  actor_name text,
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
  select s.id,
         s.sold_at,
         coalesce(pr.full_name, 'Unknown') as actor_name,
         coalesce(o.name, 'Unknown outlet') as outlet_name,
         s.total_paise,
         coalesce((
           select sum(si.qty)
             from public.sale_items si
            where si.sale_id = s.id
         ), 0)::numeric as items,
         coalesce((
           select array_agg(distinct p.name order by p.name)
             from public.sale_items si
             join public.products p on p.id = si.product_id
            where si.sale_id = s.id
         ), '{}'::text[]) as item_names
    from public.sales s
    left join public.profiles pr on pr.id = s.created_by
    left join public.outlets o on o.id = s.outlet_id
   where s.business_id = p_business
     and (is_owner or s.created_by = auth.uid())
   order by s.sold_at desc
   limit p_limit;
end;
$$;

revoke execute on function public.sales_series(uuid, timestamptz, timestamptz, text) from public, anon;
revoke execute on function public.recent_sales(uuid, integer) from public, anon;

grant execute on function public.sales_series(uuid, timestamptz, timestamptz, text) to authenticated;
grant execute on function public.recent_sales(uuid, integer) to authenticated;
