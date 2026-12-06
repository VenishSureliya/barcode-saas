-- A product no longer needs a hand-typed SKU, and an employee can propose a
-- product and its opening stock in one request.
--
-- SKU remains an internal identifier: the column is still unique per business,
-- but the database now generates one when a client inserts without it. That
-- keeps every existing row, sale and audit entry valid while removing a field
-- the shopkeeper never wanted to invent.
--
-- Opening stock is part of the add request, not a second trip. When an owner
-- approves the product, the same transaction creates the product and appends
-- the opening movement, so a partial product without stock cannot exist.

alter table public.products
  alter column sku set default (
    'SKU-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))
  );

create or replace function public.request_product_change(
  business_id uuid,
  kind public.change_kind,
  product_id uuid,
  payload jsonb
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  request_id uuid;
  opening_qty numeric;
  opening_outlet uuid;
begin
  if not public.is_member(business_id) then
    raise exception 'You do not belong to this business.';
  end if;
  if public.is_owner(business_id) then
    raise exception 'Owners edit the catalogue directly.';
  end if;

  if kind <> 'add' then
    if product_id is null then
      raise exception 'Say which product this change is for.';
    end if;
    if not exists (
      select 1
        from public.products p
       where p.id = product_id
         and p.business_id = request_product_change.business_id
    ) then
      raise exception 'That product is not in this business.';
    end if;

    -- A second request for the same product replaces the pending one.
    update public.change_requests
       set status = 'cancelled',
           decided_by = auth.uid(),
           decided_at = now(),
           note = 'Replaced by a newer request.'
     where change_requests.product_id = request_product_change.product_id
       and status = 'pending';
  else
    if product_id is not null then
      raise exception 'An addition is not attached to an existing product.';
    end if;
    if length(btrim(coalesce(payload ->> 'name', ''))) = 0 then
      raise exception 'A product needs a name.';
    end if;

    -- Opening stock is optional, but if it is present it must describe a real
    -- outlet in this business. The approval repeats the checks; this pass is
    -- only so the employee learns about the mistake before they send it.
    opening_qty := coalesce((payload ->> 'opening_qty')::numeric, 0);
    if opening_qty < 0 then
      raise exception 'Opening stock cannot be negative.';
    end if;
    if opening_qty > 0 then
      opening_outlet := nullif(payload ->> 'opening_outlet', '')::uuid;
      if opening_outlet is null then
        raise exception 'Pick the outlet the opening stock is at.';
      end if;
      if not exists (
        select 1 from public.outlets o
         where o.id = opening_outlet
           and o.business_id = request_product_change.business_id
      ) then
        raise exception 'That outlet is not in this business.';
      end if;
    end if;
  end if;

  insert into public.change_requests (business_id, product_id, kind, payload, requested_by)
  values (business_id, product_id, kind, coalesce(payload, '{}'::jsonb), auth.uid())
  returning id into request_id;

  return request_id;
end;
$$;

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
declare
  request public.change_requests;
  applied uuid;
  opening_qty numeric;
  opening_outlet uuid;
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

      -- No SKU: the column default supplies the internal identifier.
      insert into public.products (
        business_id, barcode, name, category, unit,
        cost_paise, price_paise, reorder_point
      )
      values (
        request.business_id,
        nullif(btrim(coalesce(request.payload ->> 'barcode', '')), ''),
        btrim(request.payload ->> 'name'),
        nullif(btrim(coalesce(request.payload ->> 'category', '')), ''),
        coalesce(nullif(btrim(coalesce(request.payload ->> 'unit', '')), ''), 'pc'),
        coalesce((request.payload ->> 'cost_paise')::bigint, 0),
        coalesce((request.payload ->> 'price_paise')::bigint, 0),
        coalesce((request.payload ->> 'reorder_point')::numeric, 0)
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
