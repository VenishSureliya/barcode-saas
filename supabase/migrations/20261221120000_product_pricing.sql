-- ---------------------------------------------------------------------------
-- Product-wise pricing configuration.
--
--   1. Each product stores how it is priced: margin or discount, its MRP,
--      GST percentage and the percentage(s) that belong to that method. It
--      never stores both methods' percentages.
--   2. Existing products become Margin with MRP = their current selling price,
--      0 % margin and 0 % GST, so their selling price and purchase cost are
--      unchanged. New products default to 18 % GST, editable per product.
--   3. `price_paise` and `cost_paise` remain the calculated figures every
--      existing sale, receipt, report, label, stock value and restock path
--      reads. The formulas live in two SQL helpers used by import, approvals
--      and bulk price changes; Dart has the same arithmetic in
--      `packages/core/lib/src/tenancy/product_pricing.dart`.
--   4. Bulk price changes now scale MRP, then recalculate both figures through
--      the same helpers, so a configured product never drifts from its formula.
-- ---------------------------------------------------------------------------

alter table public.products
  add column pricing_method text,
  add column mrp_paise bigint,
  add column gst_percentage numeric(7, 3),
  add column margin_percentage numeric(12, 3),
  add column selling_discount_percentage numeric(7, 3),
  add column purchasing_discount_percentage numeric(7, 3);

-- Backfill before the new columns become mandatory. The legacy product's
-- selling price is its MRP with no margin or GST; its cost stays as entered.
update public.products
   set pricing_method = 'margin',
       mrp_paise = price_paise,
       gst_percentage = 0,
       margin_percentage = 0,
       selling_discount_percentage = null,
       purchasing_discount_percentage = null;

alter table public.products
  alter column pricing_method set default 'margin',
  alter column pricing_method set not null,
  alter column mrp_paise set default 0,
  alter column mrp_paise set not null,
  alter column gst_percentage set default 18,
  alter column gst_percentage set not null,
  alter column margin_percentage set default 0;

alter table public.products
  add constraint products_pricing_method_check
    check (pricing_method in ('margin', 'discount')),
  add constraint products_mrp_non_negative
    check (mrp_paise >= 0),
  add constraint products_gst_range
    check (gst_percentage >= 0 and gst_percentage <= 100),
  add constraint products_margin_non_negative
    check (margin_percentage is null or margin_percentage >= 0),
  add constraint products_selling_discount_range
    check (
      selling_discount_percentage is null
      or (
        selling_discount_percentage >= 0
        and selling_discount_percentage <= 100
      )
    ),
  add constraint products_purchasing_discount_range
    check (
      purchasing_discount_percentage is null
      or (
        purchasing_discount_percentage >= 0
        and purchasing_discount_percentage <= 100
      )
    ),
  add constraint products_pricing_shape_check
    check (
      (
        pricing_method = 'margin'
        and margin_percentage is not null
        and selling_discount_percentage is null
        and purchasing_discount_percentage is null
      )
      or (
        pricing_method = 'discount'
        and margin_percentage is null
        and selling_discount_percentage is not null
        and purchasing_discount_percentage is not null
      )
    );

-- Products had update revoked table-wide and granted per column; the owner's
-- product form writes these new columns directly, so add them to the grant.
grant update (
  pricing_method,
  mrp_paise,
  gst_percentage,
  margin_percentage,
  selling_discount_percentage,
  purchasing_discount_percentage
) on public.products to authenticated;

-- ---------------------------------------------------------------------------
-- 1. The two formulas. They mirror calculateProductPrices in Dart: round to the
--    nearest paise after multiplying. Percentages are numeric, money is paise.
-- ---------------------------------------------------------------------------

create function public.pricing_selling_price_paise(
  p_method text,
  p_mrp_paise bigint,
  p_gst_percentage numeric,
  p_margin_percentage numeric,
  p_selling_discount_percentage numeric
)
returns bigint
language sql
immutable
set search_path = public, pg_temp
as $$
  select round(
    case
      when p_method = 'discount'
        then p_mrp_paise
          * (1 - coalesce(p_selling_discount_percentage, 0) / 100)
          * (1 + coalesce(p_gst_percentage, 0) / 100)
      else p_mrp_paise
        * (1 + coalesce(p_margin_percentage, 0) / 100)
        * (1 + coalesce(p_gst_percentage, 0) / 100)
    end
  )::bigint;
$$;

create function public.pricing_purchasing_price_paise(
  p_method text,
  p_mrp_paise bigint,
  p_gst_percentage numeric,
  p_purchasing_discount_percentage numeric,
  p_manual_cost_paise bigint
)
returns bigint
language sql
immutable
set search_path = public, pg_temp
as $$
  select case
    when p_method = 'discount'
      then round(
        p_mrp_paise
          * (1 - coalesce(p_purchasing_discount_percentage, 0) / 100)
          * (1 + coalesce(p_gst_percentage, 0) / 100)
      )::bigint
    else coalesce(p_manual_cost_paise, 0)
  end;
$$;

revoke execute on function public.pricing_selling_price_paise(
  text, bigint, numeric, numeric, numeric
) from public, anon;
revoke execute on function public.pricing_purchasing_price_paise(
  text, bigint, numeric, numeric, bigint
) from public, anon;

-- ---------------------------------------------------------------------------
-- 2. Approving a product change writes the pricing columns and the calculated
--    money in one statement. A legacy request without a pricing_method keeps
--    the old price/cost behaviour on edits and maps adds to Margin at its price.
-- ---------------------------------------------------------------------------

create or replace function public.decide_change_request(
  request_id uuid,
  approve boolean,
  decision_note text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
#variable_conflict use_variable
declare
  request public.change_requests;
  applied uuid;
  opening_qty numeric;
  opening_outlet uuid;
  pricing_method text;
  mrp_paise bigint;
  gst_percentage numeric;
  margin_percentage numeric;
  selling_discount_percentage numeric;
  purchasing_discount_percentage numeric;
  manual_cost_paise bigint;
  calculated_price_paise bigint;
  calculated_cost_paise bigint;
begin
  select * into request
    from public.change_requests
   where id = request_id
     for update;

  if not found then
    raise exception 'That request does not exist.';
  end if;
  if request.status <> 'pending' then
    raise exception 'That request has already been decided.';
  end if;
  if not public.is_owner(request.business_id) then
    raise exception 'Only an owner can decide this request.';
  end if;

  if approve then
    if request.kind = 'add' then
      if length(btrim(coalesce(request.payload ->> 'name', ''))) = 0 then
        raise exception 'A product needs a name.';
      end if;

      pricing_method := coalesce(
        nullif(btrim(coalesce(request.payload ->> 'pricing_method', '')), ''),
        'margin'
      );
      mrp_paise := coalesce(
        (request.payload ->> 'mrp_paise')::bigint,
        (request.payload ->> 'price_paise')::bigint,
        0
      );
      gst_percentage := coalesce(
        (request.payload ->> 'gst_percentage')::numeric,
        0
      );
      if pricing_method = 'margin' then
        margin_percentage := coalesce(
          (request.payload ->> 'margin_percentage')::numeric,
          0
        );
        selling_discount_percentage := null;
        purchasing_discount_percentage := null;
        manual_cost_paise := coalesce(
          (request.payload ->> 'cost_paise')::bigint,
          0
        );
      elsif pricing_method = 'discount' then
        margin_percentage := null;
        selling_discount_percentage := coalesce(
          (request.payload ->> 'selling_discount_percentage')::numeric,
          0
        );
        purchasing_discount_percentage := coalesce(
          (request.payload ->> 'purchasing_discount_percentage')::numeric,
          0
        );
        manual_cost_paise := 0;
      else
        raise exception 'Unknown pricing method "%".', pricing_method;
      end if;

      calculated_price_paise := public.pricing_selling_price_paise(
        pricing_method,
        mrp_paise,
        gst_percentage,
        margin_percentage,
        selling_discount_percentage
      );
      calculated_cost_paise := public.pricing_purchasing_price_paise(
        pricing_method,
        mrp_paise,
        gst_percentage,
        purchasing_discount_percentage,
        manual_cost_paise
      );

      -- No SKU: the column default supplies the internal identifier.
      insert into public.products (
        business_id, barcode, name, category, unit,
        cost_paise, price_paise, reorder_point,
        pricing_method, mrp_paise, gst_percentage, margin_percentage,
        selling_discount_percentage, purchasing_discount_percentage
      )
      values (
        request.business_id,
        nullif(btrim(coalesce(request.payload ->> 'barcode', '')), ''),
        btrim(request.payload ->> 'name'),
        nullif(btrim(coalesce(request.payload ->> 'category', '')), ''),
        coalesce(nullif(btrim(coalesce(request.payload ->> 'unit', '')), ''), 'pc'),
        calculated_cost_paise,
        calculated_price_paise,
        coalesce((request.payload ->> 'reorder_point')::numeric, 0),
        pricing_method,
        mrp_paise,
        gst_percentage,
        margin_percentage,
        selling_discount_percentage,
        purchasing_discount_percentage
      )
      returning id into applied;

      opening_qty := coalesce((request.payload ->> 'opening_qty')::numeric, 0);
      if opening_qty > 0 then
        opening_outlet := nullif(request.payload ->> 'opening_outlet', '')::uuid;
        if opening_outlet is null then
          raise exception 'Pick the outlet the opening stock is at.';
        end if;
        if not exists (
          select 1 from public.outlets o
           where o.id = opening_outlet
             and o.business_id = request.business_id
        ) then
          raise exception 'That outlet is not in this business.';
        end if;

        -- Credit the employee who proposed the product, not the owner who
        -- approved it: the ledger is a record of what happened, not of who
        -- pressed the final button.
        insert into public.stock_movements (
          business_id, outlet_id, product_id, kind, qty, note, created_by
        )
        values (
          request.business_id, opening_outlet, applied, 'purchase',
          opening_qty, 'Opening stock', request.requested_by
        );
      end if;

    elsif request.kind = 'edit' then
      if request.payload ? 'pricing_method' then
        pricing_method := coalesce(
          nullif(btrim(coalesce(request.payload ->> 'pricing_method', '')), ''),
          'margin'
        );
        mrp_paise := coalesce(
          (request.payload ->> 'mrp_paise')::bigint,
          (request.payload ->> 'price_paise')::bigint,
          0
        );
        gst_percentage := coalesce(
          (request.payload ->> 'gst_percentage')::numeric,
          0
        );
        if pricing_method = 'margin' then
          margin_percentage := coalesce(
            (request.payload ->> 'margin_percentage')::numeric,
            0
          );
          selling_discount_percentage := null;
          purchasing_discount_percentage := null;
          manual_cost_paise := coalesce(
            (request.payload ->> 'cost_paise')::bigint,
            0
          );
        elsif pricing_method = 'discount' then
          margin_percentage := null;
          selling_discount_percentage := coalesce(
            (request.payload ->> 'selling_discount_percentage')::numeric,
            0
          );
          purchasing_discount_percentage := coalesce(
            (request.payload ->> 'purchasing_discount_percentage')::numeric,
            0
          );
          manual_cost_paise := 0;
        else
          raise exception 'Unknown pricing method "%".', pricing_method;
        end if;

        calculated_price_paise := public.pricing_selling_price_paise(
          pricing_method,
          mrp_paise,
          gst_percentage,
          margin_percentage,
          selling_discount_percentage
        );
        calculated_cost_paise := public.pricing_purchasing_price_paise(
          pricing_method,
          mrp_paise,
          gst_percentage,
          purchasing_discount_percentage,
          manual_cost_paise
        );

        update public.products p
           set barcode = case when request.payload ? 'barcode' then nullif(request.payload ->> 'barcode', '') else p.barcode end,
               name = case when request.payload ? 'name' then request.payload ->> 'name' else p.name end,
               category = case when request.payload ? 'category' then nullif(request.payload ->> 'category', '') else p.category end,
               unit = case when request.payload ? 'unit' then request.payload ->> 'unit' else p.unit end,
               cost_paise = calculated_cost_paise,
               price_paise = calculated_price_paise,
               pricing_method = pricing_method,
               mrp_paise = mrp_paise,
               gst_percentage = gst_percentage,
               margin_percentage = margin_percentage,
               selling_discount_percentage = selling_discount_percentage,
               purchasing_discount_percentage = purchasing_discount_percentage,
               reorder_point = case when request.payload ? 'reorder_point' then (request.payload ->> 'reorder_point')::numeric else p.reorder_point end
         where p.id = request.product_id
           and p.business_id = request.business_id
        returning p.id into applied;
      else
        -- Requests created before pricing columns existed keep their old
        -- direct price/cost edit and leave the backfilled configuration alone.
        update public.products p
           set barcode = case when request.payload ? 'barcode' then nullif(request.payload ->> 'barcode', '') else p.barcode end,
               name = case when request.payload ? 'name' then request.payload ->> 'name' else p.name end,
               category = case when request.payload ? 'category' then nullif(request.payload ->> 'category', '') else p.category end,
               unit = case when request.payload ? 'unit' then request.payload ->> 'unit' else p.unit end,
               cost_paise = case when request.payload ? 'cost_paise' then (request.payload ->> 'cost_paise')::bigint else p.cost_paise end,
               price_paise = case when request.payload ? 'price_paise' then (request.payload ->> 'price_paise')::bigint else p.price_paise end,
               reorder_point = case when request.payload ? 'reorder_point' then (request.payload ->> 'reorder_point')::numeric else p.reorder_point end
         where p.id = request.product_id
           and p.business_id = request.business_id
        returning p.id into applied;
      end if;

      if applied is null then
        raise exception 'That product is no longer in this business.';
      end if;

    else
      update public.products p
         set active = false
       where p.id = request.product_id
         and p.business_id = request.business_id
      returning p.id into applied;

      if applied is null then
        raise exception 'That product is no longer in this business.';
      end if;
    end if;

    update public.change_requests
       set status = 'approved',
           decided_by = auth.uid(),
           decided_at = now(),
           note = decision_note
     where id = request.id;

    insert into public.audit_events (business_id, actor_id, action, subject, detail)
    values (
      request.business_id,
      auth.uid(),
      'change.approved',
      coalesce(request.product_id, applied)::text,
      jsonb_build_object(
        'kind', request.kind,
        'requested_by', request.requested_by,
        'request_id', request.id,
        'payload', request.payload
      )
    );
    return applied;
  end if;

  update public.change_requests
     set status = 'rejected',
         decided_by = auth.uid(),
         decided_at = now(),
         note = decision_note
   where id = request.id;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    request.business_id,
    auth.uid(),
    'change.rejected',
    coalesce(request.product_id::text, request.id::text),
    jsonb_build_object(
      'kind', request.kind,
      'requested_by', request.requested_by,
      'request_id', request.id,
      'note', decision_note
    )
  );
  return null;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. Catalogue import reads the optional pricing columns. A new file carries
--    pricing_method and MRP; an old file carries cost and price, which maps to
--    Margin with MRP = price, 0 % margin and 0 % GST so its numbers are kept.
-- ---------------------------------------------------------------------------

create or replace function public.import_catalogue(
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
  row_pricing_method text;
  row_mrp bigint;
  row_gst numeric;
  row_margin numeric;
  row_selling_discount numeric;
  row_purchasing_discount numeric;
  old_method text;
  old_mrp bigint;
  old_gst numeric;
  old_margin numeric;
  old_selling_discount numeric;
  old_purchasing_discount numeric;
  old_price bigint;
  old_cost bigint;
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
    row_unit := nullif(btrim(coalesce(row ->> 'unit', '')), '');
    row_cost := nullif(row ->> 'cost_paise', '')::bigint;
    row_price := nullif(row ->> 'price_paise', '')::bigint;
    row_reorder := nullif(row ->> 'reorder_point', '')::numeric;
    row_qty := nullif(row ->> 'opening_qty', '')::numeric;
    row_pricing_method := nullif(
      btrim(coalesce(row ->> 'pricing_method', '')),
      ''
    );
    row_mrp := nullif(row ->> 'mrp_paise', '')::bigint;
    row_gst := nullif(row ->> 'gst_percentage', '')::numeric;
    row_margin := nullif(row ->> 'margin_percentage', '')::numeric;
    row_selling_discount := nullif(
      row ->> 'selling_discount_percentage', ''
    )::numeric;
    row_purchasing_discount := nullif(
      row ->> 'purchasing_discount_percentage', ''
    )::numeric;

    if row_cost < 0 or row_price < 0 or row_reorder < 0 or row_qty < 0 then
      raise exception 'Cost, price, reorder point and quantity cannot be negative.';
    end if;

    row_id := nullif(row ->> 'product_id', '')::uuid;
    old_method := null;
    old_mrp := null;
    old_gst := null;
    old_margin := null;
    old_selling_discount := null;
    old_purchasing_discount := null;
    old_price := null;
    old_cost := null;

    if row_id is not null then
      select p.pricing_method, p.mrp_paise, p.gst_percentage,
             p.margin_percentage, p.selling_discount_percentage,
             p.purchasing_discount_percentage, p.price_paise, p.cost_paise
        into old_method, old_mrp, old_gst,
             old_margin, old_selling_discount,
             old_purchasing_discount, old_price, old_cost
        from public.products p
       where p.id = row_id
         and p.business_id = p_business
         for update;
      if not found then
        raise exception 'A product in the import is not in this business.';
      end if;
    end if;

    if row_pricing_method is not null then
      if row_pricing_method not in ('margin', 'discount') then
        raise exception 'Unknown pricing method "%".', row_pricing_method;
      end if;
      row_mrp := coalesce(row_mrp, old_mrp, old_price, row_price, 0);
      row_gst := coalesce(row_gst, old_gst, 18);
      if row_pricing_method = 'margin' then
        row_margin := coalesce(
          row_margin,
          case when old_method = 'margin' then old_margin else 0 end,
          0
        );
        row_selling_discount := null;
        row_purchasing_discount := null;
        row_cost := coalesce(row_cost, old_cost, 0);
        row_price := public.pricing_selling_price_paise(
          row_pricing_method, row_mrp, row_gst, row_margin, null
        );
        row_cost := public.pricing_purchasing_price_paise(
          row_pricing_method, row_mrp, row_gst, null, row_cost
        );
      else
        row_margin := null;
        row_selling_discount := coalesce(
          row_selling_discount,
          case when old_method = 'discount'
            then old_selling_discount else 0 end,
          0
        );
        row_purchasing_discount := coalesce(
          row_purchasing_discount,
          case when old_method = 'discount'
            then old_purchasing_discount else 0 end,
          0
        );
        row_price := public.pricing_selling_price_paise(
          row_pricing_method, row_mrp, row_gst, null, row_selling_discount
        );
        row_cost := public.pricing_purchasing_price_paise(
          row_pricing_method, row_mrp, row_gst,
          row_purchasing_discount, 0
        );
      end if;
    elsif row_cost is null and row_price is null and row_id is not null then
      -- A file that only changes a name, category or reorder point leaves the
      -- stored pricing configuration and calculated money alone.
      row_pricing_method := old_method;
      row_mrp := old_mrp;
      row_gst := old_gst;
      row_margin := old_margin;
      row_selling_discount := old_selling_discount;
      row_purchasing_discount := old_purchasing_discount;
      row_price := old_price;
      row_cost := old_cost;
    else
      -- Legacy rows carry a price and a cost directly. Treating price as MRP
      -- with no margin or GST reproduces them in the pricing model.
      row_pricing_method := 'margin';
      row_mrp := coalesce(row_price, old_price, 0);
      row_gst := 0;
      row_margin := 0;
      row_selling_discount := null;
      row_purchasing_discount := null;
      row_cost := coalesce(row_cost, old_cost, 0);
      row_price := row_mrp;
    end if;

    if row_id is not null then
      -- A missing or empty value means the row did not name that field, so the
      -- stored value stays. Clearing a barcode or a category is the product
      -- form's job, not an import's: the barcode is how the product is found
      -- next time, so a file cannot take it away by saying nothing.
      update public.products p
         set name = row_name,
             barcode = coalesce(row_barcode, p.barcode),
             category = coalesce(row_category, p.category),
             unit = coalesce(row_unit, p.unit),
             cost_paise = row_cost,
             price_paise = row_price,
             pricing_method = row_pricing_method,
             mrp_paise = row_mrp,
             gst_percentage = row_gst,
             margin_percentage = row_margin,
             selling_discount_percentage = row_selling_discount,
             purchasing_discount_percentage = row_purchasing_discount,
             reorder_point = coalesce(row_reorder, p.reorder_point)
       where p.id = row_id
         and p.business_id = p_business;

      updated_count := updated_count + 1;
    else
      insert into public.products (
        business_id, barcode, name, category, unit,
        cost_paise, price_paise, reorder_point,
        pricing_method, mrp_paise, gst_percentage, margin_percentage,
        selling_discount_percentage, purchasing_discount_percentage
      )
      values (
        p_business, row_barcode, row_name, row_category,
        coalesce(row_unit, 'pc'),
        coalesce(row_cost, 0), coalesce(row_price, 0),
        coalesce(row_reorder, 0),
        row_pricing_method, row_mrp, row_gst, row_margin,
        row_selling_discount, row_purchasing_discount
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
          coalesce(row_cost, 0), 'Opening stock from import', auth.uid()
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

-- ---------------------------------------------------------------------------
-- 4. Bulk price change scales MRP and lets the pricing helpers recompute the
--    selling price and purchase cost. A margin product keeps its manual
--    purchase cost; a discount product recalculates both.
-- ---------------------------------------------------------------------------

create or replace function public.bulk_update_prices(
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
    select p.id,
           p.price_paise,
           p.cost_paise,
           p.pricing_method,
           p.gst_percentage,
           p.margin_percentage,
           p.selling_discount_percentage,
           p.purchasing_discount_percentage,
           greatest(
             p_round_to,
             round(
               coalesce(p.mrp_paise, p.price_paise)
                 * (100 + p_percent) / 100 / p_round_to
             ) * p_round_to
           )::bigint as next_mrp
      from public.products p
     where p.business_id = p_business
       and p.active
       and (p_category is null or p_category = '' or p.category = p_category)
  ),
  priced as (
    select t.id,
           t.price_paise,
           t.cost_paise,
           t.next_mrp,
           public.pricing_selling_price_paise(
             t.pricing_method,
             t.next_mrp,
             t.gst_percentage,
             t.margin_percentage,
             t.selling_discount_percentage
           ) as next_price,
           public.pricing_purchasing_price_paise(
             t.pricing_method,
             t.next_mrp,
             t.gst_percentage,
             t.purchasing_discount_percentage,
             t.cost_paise
           ) as next_cost
      from target t
  )
  update public.products p
     set mrp_paise = pr.next_mrp,
         price_paise = pr.next_price,
         cost_paise = pr.next_cost
    from priced pr
   where p.id = pr.id
     and (
       pr.next_price <> pr.price_paise
       or pr.next_cost <> pr.cost_paise
     );

  get diagnostics updated = row_count;
  return updated;
end;
$$;

revoke execute on function public.bulk_update_prices(uuid, numeric, bigint, text) from public, anon;
grant execute on function public.bulk_update_prices(uuid, numeric, bigint, text) to authenticated;
