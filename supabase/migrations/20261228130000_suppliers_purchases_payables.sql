-- Suppliers, purchases and vendor payables (supplier udhaar).
--
-- A purchase is a header plus lines, each line linked to the stock movement
-- that brought the goods in. Payments are append-only rows (voiding sets the
-- void fields through an owner-only RPC). Purchases and payments are written
-- only through SECURITY DEFINER RPCs; members get select on the tables/views.
-- Money stays integer paise and product catalogue costs are never mutated here.

-- ---------------------------------------------------------------------------
-- 1. Suppliers: extend and tighten writes.
-- ---------------------------------------------------------------------------

alter table public.suppliers
  add column active boolean not null default true,
  add column address text;

alter table public.suppliers
  add constraint suppliers_name_not_blank check (length(btrim(name)) > 0) not valid;

drop policy if exists suppliers_write on public.suppliers;

create policy suppliers_update on public.suppliers
  for update to authenticated
  using (public.is_owner(business_id))
  with check (public.is_owner(business_id));

revoke all on public.suppliers from public, anon, authenticated;
grant select, update (name, phone, email, address, active)
  on public.suppliers to authenticated;

create function public.create_supplier(
  p_business uuid,
  p_name text,
  p_phone text default null,
  p_email text default null,
  p_address text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_phone text;
  v_email text;
  v_address text;
  v_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;
  if length(v_name) = 0 then
    raise exception 'Give the supplier a name.';
  end if;

  v_phone := nullif(btrim(coalesce(p_phone, '')), '');
  v_email := nullif(btrim(coalesce(p_email, '')), '');
  v_address := nullif(btrim(coalesce(p_address, '')), '');

  insert into public.suppliers (business_id, name, phone, email, address, active)
  values (p_business, v_name, v_phone, v_email, v_address, true)
  returning id into v_id;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    p_business,
    auth.uid(),
    'supplier.created',
    v_id::text,
    jsonb_build_object('supplier_id', v_id, 'name', v_name, 'phone', v_phone)
  );
  return v_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. Purchases, purchase items and supplier payments.
-- ---------------------------------------------------------------------------

create table public.purchases (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  supplier_id uuid not null references public.suppliers (id),
  invoice_no text,
  purchased_at timestamptz not null default now(),
  due_date date,
  lines_total_paise bigint not null check (lines_total_paise >= 0),
  adjustment_paise bigint not null default 0,
  total_paise bigint not null check (total_paise >= 0),
  note text,
  client_request_id uuid,
  created_by uuid references public.profiles (id) default auth.uid(),
  created_at timestamptz not null default now(),
  voided_at timestamptz,
  voided_by uuid references public.profiles (id),
  void_reason text,
  constraint purchases_total_check check (total_paise = lines_total_paise + adjustment_paise),
  constraint purchases_void_pair_check check ((voided_at is null) = (voided_by is null))
);

create unique index purchases_business_client_request_idx
  on public.purchases (business_id, client_request_id)
  where client_request_id is not null;
create unique index purchases_supplier_invoice_idx
  on public.purchases (business_id, supplier_id, lower(btrim(invoice_no)))
  where invoice_no is not null and voided_at is null;

create index purchases_business_time_idx
  on public.purchases (business_id, purchased_at desc);
create index purchases_supplier_time_idx
  on public.purchases (business_id, supplier_id, purchased_at desc);

create table public.purchase_items (
  id uuid primary key default gen_random_uuid(),
  purchase_id uuid not null references public.purchases (id) on delete cascade,
  business_id uuid not null references public.businesses (id) on delete cascade,
  product_id uuid not null references public.products (id),
  outlet_id uuid not null references public.outlets (id),
  qty numeric(12, 3) not null check (qty > 0),
  unit_cost_paise bigint not null check (unit_cost_paise >= 0),
  line_total_paise bigint not null check (
    line_total_paise = round(qty * unit_cost_paise)::bigint
  ),
  stock_movement_id uuid unique references public.stock_movements (id),
  created_at timestamptz not null default now()
);

create index purchase_items_purchase_idx
  on public.purchase_items (purchase_id);
create index purchase_items_business_product_idx
  on public.purchase_items (business_id, product_id);

create table public.supplier_payments (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  purchase_id uuid not null references public.purchases (id) on delete cascade,
  amount_paise bigint not null check (amount_paise > 0),
  paid_at timestamptz not null default now(),
  method text not null default 'cash'
    check (method in ('cash', 'upi', 'card', 'bank', 'other')),
  reference text,
  note text,
  client_request_id uuid,
  created_by uuid references public.profiles (id) default auth.uid(),
  created_at timestamptz not null default now(),
  voided_at timestamptz,
  voided_by uuid references public.profiles (id),
  void_reason text,
  constraint supplier_payments_void_pair_check check ((voided_at is null) = (voided_by is null))
);

create unique index supplier_payments_business_client_request_idx
  on public.supplier_payments (business_id, client_request_id)
  where client_request_id is not null;
create index supplier_payments_purchase_idx
  on public.supplier_payments (business_id, purchase_id, paid_at desc);
create index supplier_payments_business_time_idx
  on public.supplier_payments (business_id, paid_at desc);

-- Append-only except the void fields, even against a future careless caller.
create function public.guard_supplier_payment_immutable()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.business_id is distinct from old.business_id
     or new.purchase_id is distinct from old.purchase_id
     or new.amount_paise is distinct from old.amount_paise
     or new.paid_at is distinct from old.paid_at
     or new.method is distinct from old.method
     or new.reference is distinct from old.reference
     or new.note is distinct from old.note
     or new.client_request_id is distinct from old.client_request_id
     or new.created_by is distinct from old.created_by
     or new.created_at is distinct from old.created_at then
    raise exception 'A supplier payment is append-only; only its void fields can change.';
  end if;
  if old.voided_at is not null and (
       new.voided_at is distinct from old.voided_at
       or new.voided_by is distinct from old.voided_by
       or new.void_reason is distinct from old.void_reason
  ) then
    raise exception 'A voided supplier payment cannot be changed.';
  end if;
  return new;
end;
$$;

create trigger supplier_payments_guard_immutable
  before update on public.supplier_payments
  for each row execute function public.guard_supplier_payment_immutable();

-- ---------------------------------------------------------------------------
-- 3. RLS and privileges: member select on the tables, no direct writes.
-- ---------------------------------------------------------------------------

alter table public.purchases enable row level security;
alter table public.purchase_items enable row level security;
alter table public.supplier_payments enable row level security;

create policy purchases_read on public.purchases
  for select to authenticated
  using (business_id in (select public.my_business_ids()));

create policy purchase_items_read on public.purchase_items
  for select to authenticated
  using (business_id in (select public.my_business_ids()));

create policy supplier_payments_read on public.supplier_payments
  for select to authenticated
  using (business_id in (select public.my_business_ids()));

revoke all on public.purchases, public.purchase_items, public.supplier_payments
  from public, anon, authenticated;
grant select on public.purchases, public.purchase_items, public.supplier_payments
  to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Views
-- ---------------------------------------------------------------------------

create view public.purchase_balances
with (security_invoker = true) as
select
  p.id as purchase_id,
  p.business_id,
  p.supplier_id,
  coalesce(s.name, 'Unknown supplier') as supplier_name,
  p.invoice_no,
  p.purchased_at,
  p.due_date,
  p.total_paise,
  p.voided_at,
  coalesce(pay.paid_paise, 0)::bigint as paid_paise,
  case
    when p.voided_at is not null then 0::bigint
    else greatest(p.total_paise - coalesce(pay.paid_paise, 0), 0)::bigint
  end as balance_paise,
  case
    when p.voided_at is not null then 'void'
    when greatest(p.total_paise - coalesce(pay.paid_paise, 0), 0) = 0 then 'paid'
    when coalesce(pay.paid_paise, 0) > 0 then 'partly_paid'
    else 'unpaid'
  end as status
from public.purchases p
left join public.suppliers s on s.id = p.supplier_id
left join lateral (
  select coalesce(sum(sp.amount_paise), 0)::bigint as paid_paise
    from public.supplier_payments sp
   where sp.purchase_id = p.id
     and sp.voided_at is null
) pay on true;

create view public.supplier_balances
with (security_invoker = true) as
select
  s.id as supplier_id,
  s.business_id,
  s.name,
  s.phone,
  s.active,
  coalesce(sum(pb.total_paise) filter (
    where pb.purchase_id is not null and pb.voided_at is null
  ), 0)::bigint as billed_paise,
  coalesce(sum(pb.paid_paise) filter (
    where pb.purchase_id is not null and pb.voided_at is null
  ), 0)::bigint as paid_paise,
  coalesce(sum(pb.balance_paise) filter (
    where pb.purchase_id is not null and pb.voided_at is null
  ), 0)::bigint as outstanding_paise,
  (count(pb.purchase_id) filter (
    where pb.purchase_id is not null
      and pb.voided_at is null
      and pb.balance_paise > 0
  ))::bigint as open_bill_count,
  min(pb.purchased_at) filter (
    where pb.purchase_id is not null
      and pb.voided_at is null
      and pb.balance_paise > 0
  ) as oldest_open_at,
  max(pb.purchased_at) filter (
    where pb.purchase_id is not null and pb.voided_at is null
  ) as last_bill_at
from public.suppliers s
left join public.purchase_balances pb
  on pb.supplier_id = s.id
 and pb.business_id = s.business_id
group by s.id, s.business_id, s.name, s.phone, s.active;

revoke all on public.purchase_balances, public.supplier_balances from public, anon, authenticated;
grant select on public.purchase_balances, public.supplier_balances to authenticated;

-- ---------------------------------------------------------------------------
-- 5. RPCs
-- ---------------------------------------------------------------------------

create function public.record_purchase(
  p_business uuid,
  p_supplier uuid,
  p_lines jsonb,
  p_invoice_no text default null,
  p_purchased_at timestamptz default now(),
  p_due_date date default null,
  p_adjustment_paise bigint default 0,
  p_paid_now_paise bigint default 0,
  p_payment_method text default 'cash',
  p_note text default null,
  p_client_request_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_supplier public.suppliers;
  v_existing uuid;
  v_purchase_id uuid;
  v_line jsonb;
  v_product_id uuid;
  v_outlet_id uuid;
  v_qty numeric;
  v_cost bigint;
  v_line_total bigint;
  v_lines_total bigint := 0;
  v_adjustment bigint;
  v_total bigint;
  v_paid_now bigint;
  v_method text;
  v_invoice text;
  v_note text;
  v_purchased_at timestamptz;
  v_movement_id uuid;
  v_payment_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;

  if p_client_request_id is not null then
    select p.id into v_existing
      from public.purchases p
     where p.business_id = p_business
       and p.client_request_id = p_client_request_id;
    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  if p_lines is null
     or jsonb_typeof(p_lines) <> 'array'
     or jsonb_array_length(p_lines) < 1
     or jsonb_array_length(p_lines) > 100 then
    raise exception 'Add between 1 and 100 items to the purchase.';
  end if;

  select * into v_supplier
    from public.suppliers s
   where s.id = p_supplier
     and s.business_id = p_business;
  if not found then
    raise exception 'That supplier is not in this business.';
  end if;
  if not v_supplier.active then
    raise exception 'That supplier is inactive.';
  end if;

  v_adjustment := coalesce(p_adjustment_paise, 0);
  v_paid_now := coalesce(p_paid_now_paise, 0);
  if v_paid_now < 0 then
    raise exception 'The amount paid cannot be negative.';
  end if;
  v_method := lower(btrim(coalesce(p_payment_method, 'cash')));
  if length(v_method) = 0 then
    v_method := 'cash';
  end if;
  if v_method not in ('cash', 'upi', 'card', 'bank', 'other') then
    raise exception 'Choose cash, UPI, card, bank or other.';
  end if;
  v_invoice := nullif(btrim(coalesce(p_invoice_no, '')), '');
  v_note := nullif(btrim(coalesce(p_note, '')), '');
  v_purchased_at := coalesce(p_purchased_at, now());

  -- First pass: validate every line and compute the lines total.
  for v_line in select * from jsonb_array_elements(p_lines)
  loop
    v_product_id := (v_line ->> 'product_id')::uuid;
    v_outlet_id := (v_line ->> 'outlet_id')::uuid;
    v_qty := (v_line ->> 'qty')::numeric;
    v_cost := (v_line ->> 'unit_cost_paise')::bigint;

    if v_product_id is null or v_outlet_id is null or v_qty is null or v_cost is null then
      raise exception 'Every purchase line needs a product, an outlet, a quantity and a unit cost.';
    end if;
    -- purchase_items stores qty as numeric(12, 3); round here so the line
    -- total checked on insert matches the rounded quantity that is stored.
    v_qty := round(v_qty, 3);
    if v_qty <= 0 then
      raise exception 'Every purchase line needs a positive quantity.';
    end if;
    if v_cost < 0 then
      raise exception 'The unit cost cannot be negative.';
    end if;
    if not exists (
      select 1 from public.products p
       where p.id = v_product_id and p.business_id = p_business
    ) then
      raise exception 'A product in this purchase is not in this business.';
    end if;
    if not exists (
      select 1 from public.outlets o
       where o.id = v_outlet_id and o.business_id = p_business
    ) then
      raise exception 'An outlet in this purchase is not in this business.';
    end if;

    v_lines_total := v_lines_total + round(v_qty * v_cost)::bigint;
  end loop;

  v_total := v_lines_total + v_adjustment;
  if v_total < 0 then
    raise exception 'The purchase total cannot be negative.';
  end if;
  if v_paid_now > v_total then
    raise exception 'The amount paid cannot be more than the purchase total.';
  end if;

  if v_invoice is not null and exists (
    select 1 from public.purchases p
     where p.business_id = p_business
       and p.supplier_id = p_supplier
       and p.voided_at is null
       and lower(btrim(p.invoice_no)) = lower(v_invoice)
  ) then
    raise exception 'That invoice number is already recorded for this supplier.';
  end if;

  begin
    insert into public.purchases (
      business_id, supplier_id, invoice_no, purchased_at, due_date,
      lines_total_paise, adjustment_paise, total_paise, note,
      client_request_id, created_by
    ) values (
      p_business, p_supplier, v_invoice, v_purchased_at, p_due_date,
      v_lines_total, v_adjustment, v_total, v_note,
      p_client_request_id, auth.uid()
    )
    returning id into v_purchase_id;
  exception
    when unique_violation then
      if v_invoice is not null and exists (
        select 1 from public.purchases p
         where p.business_id = p_business
           and p.supplier_id = p_supplier
           and p.voided_at is null
           and lower(btrim(p.invoice_no)) = lower(v_invoice)
      ) then
        raise exception 'That invoice number is already recorded for this supplier.';
      end if;
      raise;
  end;

  -- Second pass: write the stock-in movement and its purchase item.
  for v_line in select * from jsonb_array_elements(p_lines)
  loop
    v_product_id := (v_line ->> 'product_id')::uuid;
    v_outlet_id := (v_line ->> 'outlet_id')::uuid;
    v_qty := round((v_line ->> 'qty')::numeric, 3);
    v_cost := (v_line ->> 'unit_cost_paise')::bigint;
    v_line_total := round(v_qty * v_cost)::bigint;

    insert into public.stock_movements (
      business_id, outlet_id, product_id, kind, qty, unit_cost_paise, note, created_by
    ) values (
      p_business, v_outlet_id, v_product_id, 'purchase', v_qty, v_cost, 'Purchase', auth.uid()
    )
    returning id into v_movement_id;

    insert into public.purchase_items (
      purchase_id, business_id, product_id, outlet_id, qty,
      unit_cost_paise, line_total_paise, stock_movement_id
    ) values (
      v_purchase_id, p_business, v_product_id, v_outlet_id, v_qty,
      v_cost, v_line_total, v_movement_id
    );
  end loop;

  if v_paid_now > 0 then
    insert into public.supplier_payments (
      business_id, purchase_id, amount_paise, paid_at, method, note, created_by
    ) values (
      p_business, v_purchase_id, v_paid_now, now(), v_method, 'Paid at purchase', auth.uid()
    )
    returning id into v_payment_id;
  end if;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    p_business,
    auth.uid(),
    'purchase.recorded',
    v_purchase_id::text,
    jsonb_build_object(
      'purchase_id', v_purchase_id,
      'supplier_id', p_supplier,
      'total_paise', v_total,
      'lines_total_paise', v_lines_total,
      'adjustment_paise', v_adjustment,
      'paid_now_paise', v_paid_now,
      'invoice_no', v_invoice
    )
  );

  if v_paid_now > 0 then
    insert into public.audit_events (business_id, actor_id, action, subject, detail)
    values (
      p_business,
      auth.uid(),
      'supplier_payment.recorded',
      v_payment_id::text,
      jsonb_build_object(
        'payment_id', v_payment_id,
        'purchase_id', v_purchase_id,
        'amount_paise', v_paid_now,
        'method', v_method
      )
    );
  end if;

  return v_purchase_id;
end;
$$;

create function public.record_supplier_payment(
  p_purchase uuid,
  p_amount_paise bigint,
  p_method text,
  p_paid_at timestamptz default now(),
  p_reference text default null,
  p_note text default null,
  p_client_request_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_purchase public.purchases;
  v_existing uuid;
  v_method text;
  v_paid bigint;
  v_remaining bigint;
  v_payment_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;

  select * into v_purchase
    from public.purchases p
   where p.id = p_purchase
     for update;
  if not found then
    raise exception 'That purchase was not found.';
  end if;
  if not public.is_owner(v_purchase.business_id) then
    raise exception 'Only an owner can record a supplier payment.';
  end if;

  if p_client_request_id is not null then
    select sp.id into v_existing
      from public.supplier_payments sp
     where sp.business_id = v_purchase.business_id
       and sp.client_request_id = p_client_request_id;
    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  if p_amount_paise is null or p_amount_paise <= 0 then
    raise exception 'Enter a payment amount above zero.';
  end if;
  v_method := lower(btrim(coalesce(p_method, '')));
  if v_method not in ('cash', 'upi', 'card', 'bank', 'other') then
    raise exception 'Choose cash, UPI, card, bank or other.';
  end if;
  if v_purchase.voided_at is not null then
    raise exception 'That purchase is void.';
  end if;

  select coalesce(sum(sp.amount_paise), 0) into v_paid
    from public.supplier_payments sp
   where sp.purchase_id = p_purchase
     and sp.voided_at is null;
  v_remaining := v_purchase.total_paise - v_paid;
  if p_amount_paise > v_remaining then
    raise exception 'Payment is more than the balance due on this purchase.';
  end if;

  insert into public.supplier_payments (
    business_id, purchase_id, amount_paise, paid_at, method, reference, note,
    client_request_id, created_by
  ) values (
    v_purchase.business_id,
    p_purchase,
    p_amount_paise,
    coalesce(p_paid_at, now()),
    v_method,
    nullif(btrim(coalesce(p_reference, '')), ''),
    nullif(btrim(coalesce(p_note, '')), ''),
    p_client_request_id,
    auth.uid()
  )
  returning id into v_payment_id;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    v_purchase.business_id,
    auth.uid(),
    'supplier_payment.recorded',
    v_payment_id::text,
    jsonb_build_object(
      'payment_id', v_payment_id,
      'purchase_id', p_purchase,
      'amount_paise', p_amount_paise,
      'method', v_method
    )
  );
  return v_payment_id;
end;
$$;

create function public.void_supplier_payment(
  p_payment uuid,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_payment public.supplier_payments;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;

  select * into v_payment
    from public.supplier_payments sp
   where sp.id = p_payment
     for update;
  if not found then
    raise exception 'That payment was not found.';
  end if;
  if not public.is_owner(v_payment.business_id) then
    raise exception 'Only an owner can void a supplier payment.';
  end if;
  if v_payment.voided_at is not null then
    raise exception 'That payment is already void.';
  end if;

  update public.supplier_payments
     set voided_at = now(),
         voided_by = auth.uid(),
         void_reason = v_reason
   where id = p_payment;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    v_payment.business_id,
    auth.uid(),
    'supplier_payment.voided',
    p_payment::text,
    jsonb_build_object(
      'payment_id', p_payment,
      'purchase_id', v_payment.purchase_id,
      'amount_paise', v_payment.amount_paise,
      'reason', v_reason
    )
  );
end;
$$;

create function public.void_purchase(
  p_purchase uuid,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_purchase public.purchases;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
  v_line record;
  v_available numeric;
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;

  select * into v_purchase
    from public.purchases p
   where p.id = p_purchase
     for update;
  if not found then
    raise exception 'That purchase was not found.';
  end if;
  if not public.is_owner(v_purchase.business_id) then
    raise exception 'Only an owner can void a purchase.';
  end if;
  if v_purchase.voided_at is not null then
    raise exception 'That purchase is already void.';
  end if;
  if exists (
    select 1 from public.supplier_payments sp
     where sp.purchase_id = p_purchase
       and sp.voided_at is null
  ) then
    raise exception 'Void the live payments on this purchase before voiding it.';
  end if;

  -- Reversing a purchase must not take a shelf negative: if any of the goods
  -- were already sold, damaged or transferred, the owner has to adjust stock
  -- first instead of silently inventing a shortage.
  for v_line in
    select pi.product_id,
           pi.outlet_id,
           sum(pi.qty) as qty,
           max(p.name) as product_name,
           max(o.name) as outlet_name
      from public.purchase_items pi
      join public.products p on p.id = pi.product_id
      join public.outlets o on o.id = pi.outlet_id
     where pi.purchase_id = p_purchase
     group by pi.product_id, pi.outlet_id
  loop
    select coalesce(sum(m.qty), 0)
      into v_available
      from public.stock_movements m
     where m.product_id = v_line.product_id
       and m.outlet_id = v_line.outlet_id;
    if v_available < v_line.qty then
      raise exception
        '% has only % % at %, so this purchase cannot be voided until its stock is adjusted.',
        v_line.product_name, v_available,
        coalesce((select p.unit from public.products p where p.id = v_line.product_id), 'pc'),
        v_line.outlet_name;
    end if;
  end loop;

  insert into public.stock_movements (
    business_id, outlet_id, product_id, kind, qty, unit_cost_paise, note, created_by
  )
  select pi.business_id,
         pi.outlet_id,
         pi.product_id,
         'purchase_void',
         -pi.qty,
         pi.unit_cost_paise,
         'Purchase voided',
         auth.uid()
    from public.purchase_items pi
   where pi.purchase_id = p_purchase;

  update public.purchases
     set voided_at = now(),
         voided_by = auth.uid(),
         void_reason = v_reason
   where id = p_purchase;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    v_purchase.business_id,
    auth.uid(),
    'purchase.voided',
    p_purchase::text,
    jsonb_build_object(
      'purchase_id', p_purchase,
      'supplier_id', v_purchase.supplier_id,
      'total_paise', v_purchase.total_paise,
      'reason', v_reason
    )
  );
end;
$$;

create function public.payables_summary(p_business uuid)
returns table (
  outstanding_paise bigint,
  overdue_paise bigint,
  open_bill_count bigint,
  supplier_count bigint
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_timezone text;
  v_today date;
begin
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;

  select coalesce(b.timezone, 'Asia/Kolkata')
    into v_timezone
    from public.businesses b
   where b.id = p_business;
  if v_timezone is null then
    v_timezone := 'Asia/Kolkata';
  end if;
  v_today := (now() at time zone v_timezone)::date;

  return query
  select coalesce(sum(pb.balance_paise), 0)::bigint,
         coalesce(sum(pb.balance_paise) filter (
           where pb.due_date is not null and pb.due_date < v_today
         ), 0)::bigint,
         (count(*) filter (where pb.balance_paise > 0))::bigint,
         (select count(*)
            from public.suppliers s
           where s.business_id = p_business
             and s.active)::bigint
    from public.purchase_balances pb
   where pb.business_id = p_business
     and pb.voided_at is null;
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. Execute rights
-- ---------------------------------------------------------------------------

revoke execute on function public.guard_supplier_payment_immutable() from public, anon;

revoke execute on function public.create_supplier(uuid, text, text, text, text) from public, anon;
grant execute on function public.create_supplier(uuid, text, text, text, text) to authenticated;

revoke execute on function public.record_purchase(uuid, uuid, jsonb, text, timestamptz, date, bigint, bigint, text, text, uuid) from public, anon;
grant execute on function public.record_purchase(uuid, uuid, jsonb, text, timestamptz, date, bigint, bigint, text, text, uuid) to authenticated;

revoke execute on function public.record_supplier_payment(uuid, bigint, text, timestamptz, text, text, uuid) from public, anon;
grant execute on function public.record_supplier_payment(uuid, bigint, text, timestamptz, text, text, uuid) to authenticated;

revoke execute on function public.void_supplier_payment(uuid, text) from public, anon;
grant execute on function public.void_supplier_payment(uuid, text) to authenticated;

revoke execute on function public.void_purchase(uuid, text) from public, anon;
grant execute on function public.void_purchase(uuid, text) to authenticated;

revoke execute on function public.payables_summary(uuid) from public, anon;
grant execute on function public.payables_summary(uuid) to authenticated;
