-- Restricted movement kinds: purchase voids and purchase returns are written
-- only by their SECURITY DEFINER purchase RPCs. Direct inserts and record_stock
-- keep working for every existing kind, but refuse the new restricted ones.

create or replace function public.record_stock(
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
  if p_kind::text in ('purchase_void', 'purchase_return') then
    raise exception 'Record that through a purchase.';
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

drop policy if exists movements_insert on public.stock_movements;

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
    -- Purchase void/return movements come only from their RPCs.
    and stock_movements.kind::text not in ('purchase_void', 'purchase_return')
    -- Moving stock between shops is an owner action.
    and (
      stock_movements.kind not in ('transfer_out', 'transfer_in')
      or public.is_owner(stock_movements.business_id)
    )
  );

revoke execute on function public.record_stock(uuid, uuid, uuid, public.movement_kind, numeric, bigint, text) from public, anon;
grant execute on function public.record_stock(uuid, uuid, uuid, public.movement_kind, numeric, bigint, text) to authenticated;
