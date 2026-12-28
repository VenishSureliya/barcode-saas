-- Customers and customer udhaar (receivables).
--
-- Money is integer paise and every fact is append-only. A credit sale writes a
-- positive charge to customer_ledger; a payment writes a payment header and
-- negative ledger rows allocated to specific bills. sale_balances derives each
-- bill's status from those facts, and customer_balances rolls them up per
-- customer. Legacy/paid sales (no charge ledger) stay fully paid with no
-- customer ledger involvement.

-- ---------------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------------

create table public.customers (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  name text not null check (length(btrim(name)) > 0),
  phone text,
  active boolean not null default true,
  created_by uuid references public.profiles (id) default auth.uid(),
  created_at timestamptz not null default now()
);

create index customers_business_idx
  on public.customers (business_id, name);
-- One active customer per normalized phone in a business. Inactive customers
-- keep their history and do not block a new active record.
create unique index customers_business_active_phone_idx
  on public.customers (business_id, phone)
  where active and phone is not null;

create table public.customer_payments (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  customer_id uuid not null references public.customers (id),
  outlet_id uuid not null references public.outlets (id),
  amount_paise bigint not null check (amount_paise > 0),
  method text not null check (method in ('cash', 'upi', 'card', 'bank', 'other')),
  kind text not null default 'payment' check (kind in ('payment', 'refund')),
  note text,
  client_request_id uuid not null,
  created_by uuid references public.profiles (id) default auth.uid(),
  received_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (business_id, client_request_id)
);

create index customer_payments_business_idx
  on public.customer_payments (business_id, customer_id, received_at desc);

create table public.customer_ledger (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  customer_id uuid not null references public.customers (id),
  sale_id uuid references public.sales (id),
  payment_id uuid references public.customer_payments (id),
  kind text not null check (kind in ('charge', 'payment', 'reversal', 'waiver', 'opening')),
  amount_paise bigint not null check (amount_paise <> 0),
  reverses_entry_id uuid references public.customer_ledger (id),
  note text,
  client_request_id uuid,
  created_by uuid references public.profiles (id) default auth.uid(),
  created_at timestamptz not null default now(),
  constraint customer_ledger_sign_check check (
    (kind in ('charge', 'opening') and amount_paise > 0)
    or (kind in ('payment', 'reversal', 'waiver') and amount_paise < 0)
  ),
  constraint customer_ledger_charge_sale_check check (
    kind <> 'charge' or sale_id is not null
  ),
  constraint customer_ledger_payment_shape_check check (
    kind <> 'payment' or (payment_id is not null and sale_id is not null)
  ),
  constraint customer_ledger_payment_kind_check check (
    payment_id is null or kind = 'payment'
  ),
  constraint customer_ledger_reversal_shape_check check (
    (kind = 'reversal') = (reverses_entry_id is not null)
  )
);

-- One charge per sale, and one reversal per reversed entry.
create unique index customer_ledger_charge_sale_idx
  on public.customer_ledger (sale_id)
  where kind = 'charge';
create unique index customer_ledger_reversal_idx
  on public.customer_ledger (reverses_entry_id)
  where reverses_entry_id is not null;

create index customer_ledger_business_customer_idx
  on public.customer_ledger (business_id, customer_id, created_at desc);
create index customer_ledger_sale_idx
  on public.customer_ledger (sale_id)
  where sale_id is not null;
create index customer_ledger_payment_idx
  on public.customer_ledger (payment_id)
  where payment_id is not null;

-- Customer snapshot and idempotency on a sale.
alter table public.sales
  add column customer_id uuid references public.customers (id),
  add column customer_name text,
  add column client_request_id uuid;

create unique index sales_business_client_request_idx
  on public.sales (business_id, client_request_id)
  where client_request_id is not null;
create index sales_customer_idx
  on public.sales (business_id, customer_id, sold_at desc)
  where customer_id is not null;

-- ---------------------------------------------------------------------------
-- 2. RLS and privileges. Ledger and payments are append-only: RPCs write them,
--    and no authenticated caller holds insert/update/delete grants.
-- ---------------------------------------------------------------------------

alter table public.customers enable row level security;
alter table public.customer_payments enable row level security;
alter table public.customer_ledger enable row level security;

create policy customers_read on public.customers
  for select to authenticated
  using (business_id in (select public.my_business_ids()));

create policy customer_payments_read on public.customer_payments
  for select to authenticated
  using (
    public.is_owner(business_id)
    or (public.is_member(business_id) and created_by = auth.uid())
  );

-- Owners may read the ledger directly. Employees read balances through the
-- SECURITY DEFINER RPCs (customer_bills, recent_sales); direct ledger select
-- is owner-only. The select grant itself is needed by the security_invoker
-- views below, which still apply this policy to the caller.
create policy customer_ledger_read on public.customer_ledger
  for select to authenticated
  using (public.is_owner(business_id));

revoke all on public.customers, public.customer_payments, public.customer_ledger
  from public, anon, authenticated;
grant select on public.customers, public.customer_payments, public.customer_ledger
  to authenticated;

-- ---------------------------------------------------------------------------
-- 3. Derived views
--
-- The views are security_invoker, so table RLS still scopes which sales and
-- customers the caller sees. The two small SECURITY DEFINER helpers below
-- return only ledger aggregates for a business the caller belongs to; this
-- keeps balances accurate for employees without granting them direct SELECT
-- on customer_ledger. The customer RPCs already expose customer bills to any
-- member, while direct ledger rows stay owner-only.
-- ---------------------------------------------------------------------------

create function public.sale_ledger_totals(p_sale uuid)
returns table (
  charge_count bigint,
  ledger_sum bigint,
  paid_amount bigint
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_charge_count bigint := 0;
  v_ledger_sum bigint := 0;
  v_paid_amount bigint := 0;
begin
  if auth.uid() is not null and exists (
    select 1
      from public.sales s
     where s.id = p_sale
       and public.is_member(s.business_id)
  ) then
    select count(*) filter (where cl.kind = 'charge'),
           coalesce(sum(cl.amount_paise), 0)::bigint,
           coalesce(sum(-cl.amount_paise) filter (where cl.kind = 'payment'), 0)::bigint
      into v_charge_count, v_ledger_sum, v_paid_amount
      from public.customer_ledger cl
     where cl.sale_id = p_sale;
  end if;
  return query select coalesce(v_charge_count, 0)::bigint,
                      coalesce(v_ledger_sum, 0)::bigint,
                      coalesce(v_paid_amount, 0)::bigint;
end;
$$;

create function public.customer_ledger_totals(p_customer uuid)
returns table (
  outstanding_paise bigint,
  balance_paise bigint,
  open_bill_count bigint,
  oldest_due_at timestamptz,
  last_payment_at timestamptz
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_business uuid;
  v_outstanding bigint := 0;
  v_balance bigint := 0;
  v_open_count bigint := 0;
  v_oldest timestamptz;
  v_last_payment timestamptz;
begin
  select c.business_id into v_business
    from public.customers c
   where c.id = p_customer;
  if v_business is null or auth.uid() is null or not public.is_member(v_business) then
    return query select 0::bigint, 0::bigint, 0::bigint, null::timestamptz, null::timestamptz;
    return;
  end if;

  select coalesce(sum(cl.amount_paise), 0)::bigint,
         max(cl.created_at) filter (where cl.kind = 'payment')
    into v_balance, v_last_payment
    from public.customer_ledger cl
   where cl.customer_id = p_customer;

  select greatest(
    coalesce((
      select sum(per_sale.due)
        from (
          select greatest(coalesce(sum(cl.amount_paise), 0), 0) as due
            from public.customer_ledger cl
           where cl.customer_id = p_customer
             and cl.sale_id is not null
           group by cl.sale_id
        ) per_sale
    ), 0)
    + coalesce((
      select sum(cl.amount_paise)
        from public.customer_ledger cl
       where cl.customer_id = p_customer
         and cl.sale_id is null
    ), 0),
    0
  )::bigint into v_outstanding;

  select count(*), min(bills.sold_at)
    into v_open_count, v_oldest
    from (
      select s.id, s.sold_at,
             greatest(coalesce(sum(cl.amount_paise), 0), 0) as due
        from public.sales s
        join public.customer_ledger cl on cl.sale_id = s.id
       where s.business_id = v_business
         and s.customer_id = p_customer
         and s.cancelled_at is null
       group by s.id, s.sold_at
    ) bills
   where bills.due > 0;

  return query select v_outstanding, v_balance, v_open_count, v_oldest, v_last_payment;
end;
$$;

create view public.sale_balances
with (security_invoker = true) as
select
  s.id as sale_id,
  s.business_id,
  s.total_paise,
  case
    when s.cancelled_at is not null then coalesce(l.paid_amount, 0)::bigint
    when l.charge_count = 0 then s.total_paise
    else greatest(s.total_paise - greatest(l.ledger_sum, 0), 0)::bigint
  end as paid_paise,
  case
    when s.cancelled_at is not null then 0::bigint
    when l.charge_count = 0 then 0::bigint
    else greatest(l.ledger_sum, 0)::bigint
  end as outstanding_paise,
  case
    when s.cancelled_at is not null then 'cancelled'
    when l.charge_count = 0 then 'paid'
    when greatest(l.ledger_sum, 0) <= 0 then 'paid'
    when greatest(l.ledger_sum, 0) >= s.total_paise and l.paid_amount = 0 then 'pending'
    else 'partially_paid'
  end as payment_status
from public.sales s
left join lateral public.sale_ledger_totals(s.id) l on true;

create view public.customer_balances
with (security_invoker = true) as
select
  c.id as customer_id,
  c.business_id,
  c.name,
  c.phone,
  c.active,
  l.outstanding_paise,
  l.balance_paise,
  l.open_bill_count,
  l.oldest_due_at,
  l.last_payment_at
from public.customers c
left join lateral public.customer_ledger_totals(c.id) l on true;

revoke all on public.sale_balances, public.customer_balances from public, anon, authenticated;
grant select on public.sale_balances, public.customer_balances to authenticated;

revoke execute on function public.sale_ledger_totals(uuid) from public, anon;
grant execute on function public.sale_ledger_totals(uuid) to authenticated;
revoke execute on function public.customer_ledger_totals(uuid) from public, anon;
grant execute on function public.customer_ledger_totals(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 4. RPCs
-- ---------------------------------------------------------------------------

create function public.create_customer(
  p_business uuid,
  p_name text,
  p_phone text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_phone text;
  v_existing uuid;
  v_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;
  if length(v_name) = 0 then
    raise exception 'Give the customer a name.';
  end if;

  v_phone := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g');
  if length(v_phone) >= 10 then
    v_phone := right(v_phone, 10);
  end if;
  if length(v_phone) = 0 then
    v_phone := null;
  end if;

  if v_phone is not null then
    select c.id into v_existing
      from public.customers c
     where c.business_id = p_business
       and c.phone = v_phone
       and c.active
     order by c.created_at, c.id
     limit 1;
    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  begin
    insert into public.customers (business_id, name, phone, created_by)
    values (p_business, v_name, v_phone, auth.uid())
    returning id into v_id;
  exception
    when unique_violation then
      select c.id into v_id
        from public.customers c
       where c.business_id = p_business
         and c.phone = v_phone
         and c.active
       order by c.created_at, c.id
       limit 1;
      if v_id is null then
        raise;
      end if;
      return v_id;
  end;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    p_business,
    auth.uid(),
    'customer.created',
    v_id::text,
    jsonb_build_object('customer_id', v_id, 'name', v_name, 'phone', v_phone)
  );
  return v_id;
end;
$$;

create function public.record_customer_payment(
  p_business uuid,
  p_customer uuid,
  p_amount_paise bigint,
  p_method text,
  p_outlet uuid,
  p_sale uuid default null,
  p_note text default null,
  p_client_request_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_customer public.customers;
  v_existing uuid;
  v_method text;
  v_note text;
  v_request uuid;
  v_sale public.sales;
  v_outstanding bigint;
  v_payment_id uuid;
  v_remaining bigint;
  v_alloc bigint;
  v_allocated bigint := 0;
  v_bill record;
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;

  -- Lock the customer first; cancellation locks customer before sale too.
  select * into v_customer
    from public.customers c
   where c.id = p_customer
     for update;
  if not found or v_customer.business_id <> p_business then
    raise exception 'That customer is not in this business.';
  end if;

  if p_client_request_id is not null then
    select cp.id into v_existing
      from public.customer_payments cp
     where cp.business_id = p_business
       and cp.client_request_id = p_client_request_id;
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
  v_note := nullif(btrim(coalesce(p_note, '')), '');
  if not exists (
    select 1 from public.outlets o
     where o.id = p_outlet and o.business_id = p_business
  ) then
    raise exception 'That outlet is not in this business.';
  end if;
  v_request := coalesce(p_client_request_id, gen_random_uuid());

  if p_sale is not null then
    select * into v_sale
      from public.sales s
     where s.id = p_sale
       and s.business_id = p_business
       for update;
    if not found then
      raise exception 'That bill was not found.';
    end if;
    if v_sale.customer_id is distinct from p_customer then
      raise exception 'That bill does not belong to this customer.';
    end if;
    if v_sale.cancelled_at is not null then
      raise exception 'That bill is cancelled.';
    end if;
    select greatest(coalesce(sum(cl.amount_paise), 0), 0)
      into v_outstanding
      from public.customer_ledger cl
     where cl.sale_id = p_sale;
    if p_amount_paise > v_outstanding then
      raise exception 'Payment is more than this bill still owes.';
    end if;
  end if;

  insert into public.customer_payments (
    id, business_id, customer_id, outlet_id, amount_paise, method, kind,
    note, client_request_id, created_by
  ) values (
    gen_random_uuid(), p_business, p_customer, p_outlet, p_amount_paise, v_method,
    'payment', v_note, v_request, auth.uid()
  )
  returning id into v_payment_id;

  if p_sale is not null then
    insert into public.customer_ledger (
      business_id, customer_id, sale_id, payment_id, kind, amount_paise,
      note, client_request_id, created_by
    ) values (
      p_business, p_customer, p_sale, v_payment_id, 'payment', -p_amount_paise,
      v_note, v_request, auth.uid()
    );
    v_allocated := p_amount_paise;
  else
    v_remaining := p_amount_paise;
    for v_bill in
      select s.id as sale_id,
             greatest(coalesce(sum(cl.amount_paise), 0), 0)::bigint as due
        from public.sales s
        join public.customer_ledger cl on cl.sale_id = s.id
       where s.business_id = p_business
         and s.customer_id = p_customer
         and s.cancelled_at is null
       group by s.id, s.sold_at
      having greatest(coalesce(sum(cl.amount_paise), 0), 0) > 0
       order by s.sold_at, s.id
    loop
      exit when v_remaining <= 0;
      v_alloc := least(v_remaining, v_bill.due);
      insert into public.customer_ledger (
        business_id, customer_id, sale_id, payment_id, kind, amount_paise,
        note, client_request_id, created_by
      ) values (
        p_business, p_customer, v_bill.sale_id, v_payment_id, 'payment', -v_alloc,
        v_note, v_request, auth.uid()
      );
      v_allocated := v_allocated + v_alloc;
      v_remaining := v_remaining - v_alloc;
    end loop;
    if v_remaining > 0 then
      raise exception 'Payment is more than this customer owes.';
    end if;
  end if;

  if v_allocated <> p_amount_paise then
    raise exception 'The payment could not be allocated in full.';
  end if;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    p_business,
    auth.uid(),
    'payment.received',
    v_payment_id::text,
    jsonb_build_object(
      'payment_id', v_payment_id,
      'customer_id', p_customer,
      'amount_paise', p_amount_paise,
      'method', v_method,
      'outlet_id', p_outlet,
      'sale_id', p_sale
    )
  );

  return v_payment_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Extend record_sale: customer snapshot, credit charge, optional deposit,
--    and idempotency. The old 4-arg signature is dropped first so the defaults
--    below serve old positional and named callers without overload ambiguity.
-- ---------------------------------------------------------------------------

drop function public.record_sale(uuid, uuid, jsonb, text);

create function public.record_sale(
  p_business uuid,
  p_outlet uuid,
  p_lines jsonb,
  p_payment_method text default null,
  p_customer_id uuid default null,
  p_customer_name text default null,
  p_amount_paid_paise bigint default null,
  p_client_request_id uuid default null,
  p_deposit_method text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  sale_id uuid;
  existing_sale uuid;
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
  v_method text;
  v_customer_id uuid;
  v_customer_name text;
  v_customer_name_input text;
  v_deposit bigint := 0;
  v_deposit_method text;
  v_payment_id uuid;
  v_payment_request uuid;
begin
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;

  if p_client_request_id is not null then
    select s.id into existing_sale
      from public.sales s
     where s.business_id = p_business
       and s.client_request_id = p_client_request_id;
    if existing_sale is not null then
      return existing_sale;
    end if;
  end if;

  if p_lines is null
     or jsonb_typeof(p_lines) <> 'array'
     or jsonb_array_length(p_lines) = 0 then
    raise exception 'Add at least one item to the sale.';
  end if;

  v_method := lower(btrim(coalesce(p_payment_method, '')));
  if length(v_method) = 0 then
    v_method := null;
  end if;
  if v_method is not null and v_method not in ('cash', 'upi', 'card', 'credit') then
    raise exception 'Choose cash, UPI, card or credit.';
  end if;
  if v_method = 'credit' and p_customer_id is null then
    raise exception 'Choose a customer for a credit sale.';
  end if;
  v_deposit_method := lower(btrim(coalesce(p_deposit_method, '')));
  if length(v_deposit_method) = 0 then
    v_deposit_method := 'cash';
  end if;
  if v_deposit_method not in ('cash', 'upi', 'card', 'bank', 'other') then
    raise exception 'Choose cash, UPI, card, bank or other.';
  end if;

  select o.name into outlet_name
    from public.outlets o
   where o.id = p_outlet and o.business_id = p_business;
  if not found then
    raise exception 'That outlet is not in this business.';
  end if;

  v_customer_name_input := nullif(btrim(coalesce(p_customer_name, '')), '');
  if p_customer_id is not null then
    select c.id, c.name into v_customer_id, v_customer_name
      from public.customers c
     where c.id = p_customer_id and c.business_id = p_business;
    if not found then
      raise exception 'That customer is not in this business.';
    end if;
  else
    v_customer_id := null;
    v_customer_name := null;
  end if;
  if v_customer_name is null then
    v_customer_name := v_customer_name_input;
  end if;

  insert into public.sales (
    business_id, outlet_id, total_paise, payment_method,
    customer_id, customer_name, client_request_id, created_by
  ) values (
    p_business, p_outlet, 0, v_method,
    v_customer_id, v_customer_name, p_client_request_id, auth.uid()
  )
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
    ) values (sale_id, line_product, line_qty, line_price, line_cost);

    insert into public.stock_movements (
      business_id, outlet_id, product_id, kind, qty, unit_cost_paise, note, created_by
    ) values (
      p_business, p_outlet, line_product, 'sale', -line_qty, line_cost, 'Sale', auth.uid()
    );

    total := total + round(line_price * line_qty)::bigint;
  end loop;

  update public.sales set total_paise = total where id = sale_id;

  if v_method = 'credit' then
    v_deposit := coalesce(p_amount_paid_paise, 0);
    if v_deposit < 0 then
      raise exception 'The amount paid cannot be negative.';
    end if;
    if total <= 0 then
      raise exception 'A credit sale needs a positive total.';
    end if;
    if v_deposit >= total then
      raise exception 'A credit sale must leave a balance due.';
    end if;

    insert into public.customer_ledger (
      business_id, customer_id, sale_id, payment_id, kind, amount_paise,
      note, client_request_id, created_by
    ) values (
      p_business, v_customer_id, sale_id, null, 'charge', total,
      'Credit sale', p_client_request_id, auth.uid()
    );

    if v_deposit > 0 then
      v_payment_request := coalesce(p_client_request_id, gen_random_uuid());
      insert into public.customer_payments (
        business_id, customer_id, outlet_id, amount_paise, method, kind,
        note, client_request_id, created_by
      ) values (
        p_business, v_customer_id, p_outlet, v_deposit, v_deposit_method, 'payment',
        'Deposit on credit sale', v_payment_request, auth.uid()
      )
      returning id into v_payment_id;

      insert into public.customer_ledger (
        business_id, customer_id, sale_id, payment_id, kind, amount_paise,
        note, client_request_id, created_by
      ) values (
        p_business, v_customer_id, sale_id, v_payment_id, 'payment', -v_deposit,
        'Deposit on credit sale', v_payment_request, auth.uid()
      );
    end if;

    insert into public.audit_events (business_id, actor_id, action, subject, detail)
    values (
      p_business,
      auth.uid(),
      'sale.credit',
      sale_id::text,
      jsonb_build_object(
        'sale_id', sale_id,
        'customer_id', v_customer_id,
        'customer_name', v_customer_name,
        'total_paise', total,
        'amount_paid_paise', v_deposit
      )
    );
  end if;

  return sale_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. Cancellation with credit reversals.
-- ---------------------------------------------------------------------------

create or replace function public.cancel_sale(p_sale uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  sale_row public.sales;
  charge_row public.customer_ledger;
  v_has_charge boolean := false;
  v_has_payment boolean := false;
  v_paid bigint := 0;
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;

  select * into sale_row
    from public.sales
   where id = p_sale;

  if not found or not public.is_member(sale_row.business_id) then
    raise exception 'That sale was not found.';
  end if;

  -- Match record_customer_payment's lock order: customer before sale.
  if sale_row.customer_id is not null then
    perform 1 from public.customers c
     where c.id = sale_row.customer_id
       for update;
  end if;

  select * into sale_row
    from public.sales
   where id = p_sale
     for update;
  if not found then
    raise exception 'That sale was not found.';
  end if;

  if not (public.is_owner(sale_row.business_id) or sale_row.created_by = auth.uid()) then
    raise exception 'Only an owner or the seller can cancel this sale.';
  end if;

  if sale_row.cancelled_at is not null then
    raise exception 'This sale is already cancelled.';
  end if;

  select exists (
    select 1 from public.customer_ledger cl
     where cl.sale_id = p_sale and cl.kind = 'charge'
  ) into v_has_charge;
  select exists (
    select 1 from public.customer_ledger cl
     where cl.sale_id = p_sale and cl.kind = 'payment'
  ) into v_has_payment;
  -- A payment recorded against a credit bill is a separate fact (a deposit or
  -- a collection) that cancelling would strand. Refuse for everyone, owners
  -- included, until the money is refunded or adjusted; unpaid credit bills
  -- still cancel normally.
  if v_has_charge and v_has_payment then
    raise exception 'This bill has a payment recorded. Refund or adjust the payment before cancelling.';
  end if;

  insert into public.stock_movements (
    business_id, outlet_id, product_id, kind, qty, unit_cost_paise, note, created_by
  )
  select sale_row.business_id,
         sale_row.outlet_id,
         si.product_id,
         'return',
         si.qty,
         si.unit_cost_paise,
         'Sale cancelled',
         auth.uid()
    from public.sale_items si
   where si.sale_id = p_sale;

  select * into charge_row
    from public.customer_ledger cl
   where cl.sale_id = p_sale
     and cl.kind = 'charge'
   limit 1;

  if charge_row.id is not null then
    insert into public.customer_ledger (
      business_id, customer_id, sale_id, payment_id, kind, amount_paise,
      reverses_entry_id, note, client_request_id, created_by
    ) values (
      sale_row.business_id,
      coalesce(charge_row.customer_id, sale_row.customer_id),
      p_sale,
      null,
      'reversal',
      -sale_row.total_paise,
      charge_row.id,
      'Sale cancelled',
      null,
      auth.uid()
    );
  end if;

  select coalesce(sum(-cl.amount_paise), 0) into v_paid
    from public.customer_ledger cl
   where cl.sale_id = p_sale
     and cl.kind = 'payment';

  update public.sales
     set cancelled_at = now(),
         cancelled_by = auth.uid()
   where id = p_sale;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    sale_row.business_id,
    auth.uid(),
    'sale.cancelled',
    p_sale::text,
    jsonb_build_object(
      'sale_id', p_sale,
      'outlet_id', sale_row.outlet_id,
      'total_paise', sale_row.total_paise,
      'seller_id', sale_row.created_by,
      'customer_id', sale_row.customer_id,
      'paid_paise', v_paid
    )
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. Reads: recent activity gains bill/customer/payment columns; customer_bills
--    lists a customer's open and paid credit bills for the khata page.
-- ---------------------------------------------------------------------------

drop function public.recent_sales(uuid, integer);

create function public.recent_sales(
  p_business uuid,
  p_limit integer default 8
)
returns table (
  sale_id uuid,
  event_kind text,
  occurred_at timestamptz,
  sold_at timestamptz,
  actor_name text,
  seller_name text,
  outlet_name text,
  total_paise bigint,
  items numeric,
  item_names text[],
  bill_no text,
  customer_name text,
  payment_status text,
  outstanding_paise bigint,
  paid_paise bigint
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
  with visible_sales as (
    select s.id,
           s.sold_at,
           s.cancelled_at,
           s.cancelled_by,
           s.created_by,
           s.outlet_id,
           s.total_paise,
           s.bill_no,
           s.customer_name
      from public.sales s
     where s.business_id = p_business
       and (is_owner or s.created_by = auth.uid())
  ),
  events as (
    select vs.id as sale_id,
           'sale'::text as event_kind,
           vs.sold_at as occurred_at,
           vs.sold_at as sold_at,
           vs.created_by as actor_id,
           vs.created_by as seller_id,
           vs.outlet_id,
           vs.total_paise,
           vs.bill_no,
           vs.customer_name
      from visible_sales vs
    union all
    select vs.id,
           'cancelled',
           vs.cancelled_at,
           vs.sold_at,
           coalesce(vs.cancelled_by, vs.created_by),
           vs.created_by,
           vs.outlet_id,
           vs.total_paise,
           vs.bill_no,
           vs.customer_name
      from visible_sales vs
     where vs.cancelled_at is not null
  )
  select e.sale_id,
         e.event_kind,
         e.occurred_at,
         e.sold_at,
         coalesce(actor.full_name, 'Unknown') as actor_name,
         coalesce(seller.full_name, 'Unknown') as seller_name,
         coalesce(o.name, 'Unknown outlet') as outlet_name,
         e.total_paise,
         coalesce((
           select sum(si.qty)
             from public.sale_items si
            where si.sale_id = e.sale_id
         ), 0)::numeric as items,
         coalesce((
           select array_agg(distinct p.name order by p.name)
             from public.sale_items si
             join public.products p on p.id = si.product_id
            where si.sale_id = e.sale_id
         ), '{}'::text[]) as item_names,
         e.bill_no,
         e.customer_name,
         case
           when e.event_kind = 'cancelled' then 'cancelled'
           else coalesce(sb.payment_status, 'paid')
         end as payment_status,
         case
           when e.event_kind = 'cancelled' then 0::bigint
           else coalesce(sb.outstanding_paise, 0)::bigint
         end as outstanding_paise,
         coalesce(sb.paid_paise, 0)::bigint as paid_paise
    from events e
    left join public.sale_balances sb on sb.sale_id = e.sale_id
    left join public.profiles actor on actor.id = e.actor_id
    left join public.profiles seller on seller.id = e.seller_id
    left join public.outlets o on o.id = e.outlet_id
   order by e.occurred_at desc, e.event_kind asc
   limit p_limit;
end;
$$;

create function public.customer_bills(p_customer uuid)
returns table (
  sale_id uuid,
  bill_no text,
  sold_at timestamptz,
  outlet_name text,
  total_paise bigint,
  paid_paise bigint,
  outstanding_paise bigint,
  payment_status text
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_customer public.customers;
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;

  select * into v_customer
    from public.customers c
   where c.id = p_customer;
  if not found or not public.is_member(v_customer.business_id) then
    raise exception 'That customer was not found.';
  end if;

  return query
  select s.id,
         s.bill_no,
         s.sold_at,
         coalesce(o.name, 'Unknown outlet') as outlet_name,
         sb.total_paise,
         sb.paid_paise,
         sb.outstanding_paise,
         sb.payment_status
    from public.sales s
    join public.sale_balances sb on sb.sale_id = s.id
    left join public.outlets o on o.id = s.outlet_id
   where s.business_id = v_customer.business_id
     and s.customer_id = p_customer
     and s.cancelled_at is null
   order by s.sold_at, s.id;
end;
$$;

-- ---------------------------------------------------------------------------
-- 8. Execute rights
-- ---------------------------------------------------------------------------

revoke execute on function public.create_customer(uuid, text, text) from public, anon;
grant execute on function public.create_customer(uuid, text, text) to authenticated;

revoke execute on function public.record_customer_payment(uuid, uuid, bigint, text, uuid, uuid, text, uuid) from public, anon;
grant execute on function public.record_customer_payment(uuid, uuid, bigint, text, uuid, uuid, text, uuid) to authenticated;

revoke execute on function public.record_sale(uuid, uuid, jsonb, text, uuid, text, bigint, uuid, text) from public, anon;
grant execute on function public.record_sale(uuid, uuid, jsonb, text, uuid, text, bigint, uuid, text) to authenticated;

revoke execute on function public.cancel_sale(uuid) from public, anon;
grant execute on function public.cancel_sale(uuid) to authenticated;

revoke execute on function public.recent_sales(uuid, integer) from public, anon;
grant execute on function public.recent_sales(uuid, integer) to authenticated;

revoke execute on function public.customer_bills(uuid) from public, anon;
grant execute on function public.customer_bills(uuid) to authenticated;
