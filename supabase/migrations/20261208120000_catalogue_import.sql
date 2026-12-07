-- Importing a catalogue is one decision, so it is one transaction.
--
-- The client parses and reviews the file, but the write happens here: every
-- product is created or updated and every opening movement appended in a single
-- call. If one row is wrong the whole import rolls back, which is the only
-- honest answer when a shop is replacing its item list.
--
-- Opening stock is written only for a product created by this same call. That
-- makes re-running the same file safe: matched products are updated and their
-- stock is left alone, so a second import cannot double the shelf.

create function public.import_catalogue(
  p_business uuid,
  p_rows jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  row jsonb;
  row_id uuid;
  row_name text;
  row_barcode text;
  row_category text;
  row_unit text;
  row_cost bigint;
  row_price bigint;
  row_reorder numeric;
  row_qty numeric;
  row_outlet uuid;
  created_count integer := 0;
  updated_count integer := 0;
  movement_count integer := 0;
begin
  if not public.is_owner(p_business) then
    raise exception 'Only an owner can import the catalogue.';
  end if;
  if p_rows is null
     or jsonb_typeof(p_rows) <> 'array'
     or jsonb_array_length(p_rows) = 0 then
    raise exception 'The import has no rows.';
  end if;
  if jsonb_array_length(p_rows) > 2000 then
    raise exception 'Import at most 2000 products at a time.';
  end if;

  for row in select * from jsonb_array_elements(p_rows)
  loop
    row_name := btrim(coalesce(row ->> 'name', ''));
    if length(row_name) = 0 then
      raise exception 'Every row needs a product name.';
    end if;

    row_barcode := nullif(btrim(coalesce(row ->> 'barcode', '')), '');
    row_category := nullif(btrim(coalesce(row ->> 'category', '')), '');
    row_unit := coalesce(nullif(btrim(coalesce(row ->> 'unit', '')), ''), 'pc');
    row_cost := coalesce((row ->> 'cost_paise')::bigint, 0);
    row_price := coalesce((row ->> 'price_paise')::bigint, 0);
    row_reorder := coalesce((row ->> 'reorder_point')::numeric, 0);
    row_qty := coalesce((row ->> 'opening_qty')::numeric, 0);

    if row_cost < 0 or row_price < 0 or row_reorder < 0 or row_qty < 0 then
      raise exception 'Cost, price, reorder point and quantity cannot be negative.';
    end if;

    row_id := nullif(row ->> 'product_id', '')::uuid;

    if row_id is not null then
      if not exists (
        select 1
          from public.products p
         where p.id = row_id
           and p.business_id = p_business
      ) then
        raise exception 'A product in the import is not in this business.';
      end if;

      update public.products
         set name = row_name,
             barcode = row_barcode,
             category = row_category,
             unit = row_unit,
             cost_paise = row_cost,
             price_paise = row_price,
             reorder_point = row_reorder
       where id = row_id
         and business_id = p_business;

      updated_count := updated_count + 1;
    else
      insert into public.products (
        business_id, barcode, name, category, unit,
        cost_paise, price_paise, reorder_point
      )
      values (
        p_business, row_barcode, row_name, row_category, row_unit,
        row_cost, row_price, row_reorder
      )
      returning id into row_id;

      created_count := created_count + 1;

      if row_qty > 0 then
        row_outlet := nullif(row ->> 'outlet_id', '')::uuid;
        if row_outlet is null or not exists (
          select 1
            from public.outlets o
           where o.id = row_outlet
             and o.business_id = p_business
        ) then
          raise exception 'Opening stock needs an outlet in this business.';
        end if;

        insert into public.stock_movements (
          business_id, outlet_id, product_id, kind, qty,
          unit_cost_paise, note, created_by
        )
        values (
          p_business, row_outlet, row_id, 'purchase', row_qty,
          row_cost, 'Opening stock from import', auth.uid()
        );

        movement_count := movement_count + 1;
      end if;
    end if;
  end loop;

  return jsonb_build_object(
    'created', created_count,
    'updated', updated_count,
    'movements', movement_count
  );
end;
$$;

revoke execute on function public.import_catalogue(uuid, jsonb) from public, anon;
grant execute on function public.import_catalogue(uuid, jsonb) to authenticated;
