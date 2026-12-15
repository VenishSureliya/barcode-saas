-- A sale cannot take more than the outlet holds.
--
-- `record_sale` used to write the movement and ask questions later, so an
-- outlet could be sold into negative stock and the ledger silently disagreed
-- with the shelf. The web counter already warned ("None at this outlet"), but a
-- warning is not a constraint: a stale screen, a second tab or a script could
-- still oversell. The check belongs where every sale passes.
--
-- The line is checked against the sum of the outlet's movements in the same
-- transaction, so two lines of the same product in one cart are counted
-- together, and the whole sale rolls back if any line cannot leave.

create or replace function public.record_sale(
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
  line_name text;
  line_unit text;
  outlet_name text;
  available numeric;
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

  select o.name into outlet_name
    from public.outlets o
   where o.id = p_outlet and o.business_id = p_business;

  if not found then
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

    select p.price_paise, p.cost_paise, p.name, p.unit
      into line_price, line_cost, line_name, line_unit
      from public.products p
     where p.id = line_product
       and p.business_id = p_business;

    if not found then
      raise exception 'A product in this sale is not in this business.';
    end if;

    -- What is on the shelf here right now. Movements already written for the
    -- lines above are in the sum, so a product listed twice is counted twice.
    select coalesce(sum(m.qty), 0) into available
      from public.stock_movements m
     where m.product_id = line_product
       and m.outlet_id = p_outlet;

    if available < line_qty then
      raise exception
        '% has % % at %, so this sale cannot take %.',
        line_name, available, line_unit, outlet_name, line_qty;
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
