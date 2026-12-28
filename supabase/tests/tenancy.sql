-- Tenancy assertions.
--
-- Run against a database that has just been migrated. Every block below acts
-- as a real signed-in user: `set role authenticated` plus the JWT subject the
-- API would send, then reads and writes through the same policies PostgREST
-- will hit. Nothing here is asserted as the migration owner.
--
-- It is written for the Supabase SQL editor as well as the local harness, so it
-- leaves no objects behind unless an assertion fails. It also rolls back, so
-- running it against a real project changes nothing.

begin;

-- ---------------------------------------------------------------------------
-- Setup: four identities, and one place to keep ids we need across blocks.
-- ---------------------------------------------------------------------------

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'asha@example.test'),
  ('00000000-0000-0000-0000-00000000000b', 'bharat@example.test'),
  ('00000000-0000-0000-0000-00000000000e', 'esha@example.test'),
  ('00000000-0000-0000-0000-00000000000d', 'dev@example.test');

create table public._fixture (k text primary key, v text);
-- The real project turns on RLS for every new table in `public` (an event
-- trigger does it), which would make these lookups return no rows to a
-- signed-in caller. The fixture is a scratch table, not a tenant.
alter table public._fixture disable row level security;
grant select on public._fixture to authenticated;

-- Alpha, created by Asha.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
select public.create_business('Alpha', 'Asha', 'Alpha Main');
reset role;

-- Beta, created by Bharat.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000b';
select public.create_business('Beta', 'Bharat', 'Beta Main');
reset role;

insert into public._fixture (k, v)
select 'alpha', id::text from public.businesses where name = 'Alpha'
union all
select 'beta', id::text from public.businesses where name = 'Beta'
union all
select 'alpha_main', o.id::text
  from public.outlets o join public.businesses b on b.id = o.business_id
 where b.name = 'Alpha' and o.name = 'Alpha Main';

-- ---------------------------------------------------------------------------
-- Isolation: a member sees their business and nothing else.
-- ---------------------------------------------------------------------------

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
do $$
declare n integer;
begin
  select count(*) into n from public.businesses;
  if n <> 1 then raise exception 'Asha should see exactly 1 business, saw %', n; end if;
  if not exists (select 1 from public.businesses where name = 'Alpha') then
    raise exception 'Asha cannot see her own business';
  end if;
  select count(*) into n from public.products;
  if n <> 0 then raise exception 'Asha should see no products yet, saw %', n; end if;
end $$;
reset role;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000b';
do $$
declare n integer;
begin
  select count(*) into n from public.businesses;
  if n <> 1 then raise exception 'Bharat should see exactly 1 business, saw %', n; end if;
  if exists (select 1 from public.businesses where name = 'Alpha') then
    raise exception 'Bharat can see another tenant';
  end if;
end $$;
reset role;

-- A write into another tenant is refused by the insert policy, not by luck.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
do $$
declare succeeded boolean := false;
begin
  begin
    insert into public.products (business_id, sku, name, price_paise)
    values ((select v::uuid from public._fixture where k = 'beta'), 'X-1', 'Intruder', 1);
    succeeded := true;
  exception
    when insufficient_privilege then null;
  end;
  if succeeded then raise exception 'Asha wrote into Beta'; end if;
end $$;
reset role;

-- ---------------------------------------------------------------------------
-- An owner can run the shop: catalogue, stock, a sale.
-- ---------------------------------------------------------------------------

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
insert into public.products (business_id, sku, barcode, name, category, cost_paise, price_paise)
values ((select v::uuid from public._fixture where k = 'alpha'), 'AW-1', '8901000000017', 'Alpha Widget', 'Tools', 4000, 9000);

insert into public.stock_movements (business_id, outlet_id, product_id, kind, qty, unit_cost_paise)
select (select v::uuid from public._fixture where k = 'alpha'),
       (select v::uuid from public._fixture where k = 'alpha_main'),
       p.id, 'purchase', 10, 4000
  from public.products p where p.sku = 'AW-1';

insert into public.sales (business_id, outlet_id, total_paise, payment_method)
select (select v::uuid from public._fixture where k = 'alpha'),
       (select v::uuid from public._fixture where k = 'alpha_main'),
       9000, 'cash';

insert into public.sale_items (sale_id, product_id, qty, unit_price_paise, unit_cost_paise)
select s.id, p.id, 1, 9000, 4000
  from public.sales s, public.products p
 where p.sku = 'AW-1';
reset role;

insert into public._fixture (k, v)
select 'widget', id::text from public.products
 where sku = 'AW-1'
   and business_id = (select v::uuid from public._fixture where k = 'alpha');

-- The owner's own edit applies at once and is still recorded.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
update public.products set price_paise = 9500 where sku = 'AW-1';
do $$
declare n integer;
begin
  select count(*) into n from public.audit_events where action = 'product.updated';
  if n < 1 then raise exception 'an owner edit was not audited'; end if;
end $$;
reset role;

-- ---------------------------------------------------------------------------
-- An employee joins with a key and a request, and is then bounded by policy.
-- ---------------------------------------------------------------------------

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
insert into public.business_keys (business_id, role)
values ((select v::uuid from public._fixture where k = 'alpha'), 'employee');
reset role;

-- Every lookup below is pinned to Alpha. These run as the migration owner, who
-- sees every tenant, so an unpinned lookup would also find a real business's
-- key or request and the fixture row would become ambiguous.
insert into public._fixture (k, v)
select 'employee_key', code from public.business_keys
 where business_id = (select v::uuid from public._fixture where k = 'alpha')
   and role = 'employee' and used_at is null;

-- An employee cannot read keys: the grant exists, the policy returns nothing.
-- Redemption therefore has to be a function, which reads the row as definer.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000e';
do $$
declare n integer;
begin
  select count(*) into n from public.business_keys;
  if n <> 0 then raise exception 'an employee can read % business keys', n; end if;
end $$;

select public.redeem_business_key((select v from public._fixture where k = 'employee_key'), 'Esha');
reset role;

insert into public._fixture (k, v)
select 'employee_request', id::text from public.join_requests
 where business_id = (select v::uuid from public._fixture where k = 'alpha')
   and status = 'pending';

-- Before approval the invitee can read only their own request, with the
-- business name the RLS policy would otherwise hide.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000e';
do $$
declare mine record;
begin
  select * into mine from public.my_join_requests() limit 1;
  if mine.business_name <> 'Alpha' then
    raise exception 'the invitee cannot name the business they asked to join (%)', mine.business_name;
  end if;
  if mine.status <> 'pending' then
    raise exception 'the invitee sees status % before a decision', mine.status;
  end if;
end $$;
reset role;

-- A key is one-time, spent on redemption rather than approval.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000b';
do $$
declare succeeded boolean := false;
begin
  begin
    perform public.redeem_business_key((select v from public._fixture where k = 'employee_key'), 'Bharat');
    succeeded := true;
  exception
    when raise_exception then null;
  end;
  if succeeded then raise exception 'a spent key was accepted twice'; end if;
end $$;
reset role;

-- A revoked key is refused too, and the owner who revoked it is the only one
-- who can.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
insert into public.business_keys (business_id, role)
values ((select v::uuid from public._fixture where k = 'alpha'), 'employee');
reset role;

insert into public._fixture (k, v)
select 'revoked_key_id', id::text from public.business_keys
 where business_id = (select v::uuid from public._fixture where k = 'alpha')
   and used_at is null and revoked_at is null and role = 'employee'
 order by created_at desc limit 1;

insert into public._fixture (k, v)
select 'revoked_key_code', code from public.business_keys
 where id = (select v::uuid from public._fixture where k = 'revoked_key_id');

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
select public.revoke_business_key((select v::uuid from public._fixture where k = 'revoked_key_id'));
reset role;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000d';
do $$
declare succeeded boolean := false;
begin
  begin
    perform public.redeem_business_key(
      (select v from public._fixture where k = 'revoked_key_code'), 'Dev'
    );
    succeeded := true;
  exception
    when raise_exception then null;
  end;
  if succeeded then raise exception 'a revoked key was accepted'; end if;
end $$;
reset role;

-- The owner sees the request with the name the invitee gave.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
do $$
declare pending public.join_requests;
begin
  select * into pending
    from public.join_requests
   where id = (select v::uuid from public._fixture where k = 'employee_request');
  if pending.member_name <> 'Esha' then
    raise exception 'the request does not carry the name given (% )', pending.member_name;
  end if;
end $$;

select public.decide_join_request((select v::uuid from public._fixture where k = 'employee_request'), true, null);
reset role;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000e';
do $$
declare n integer;
begin
  if not exists (select 1 from public.businesses where name = 'Alpha') then
    raise exception 'an approved employee cannot see the business';
  end if;
  select count(*) into n from public.products;
  if n <> 1 then raise exception 'an employee should see the catalogue, saw %', n; end if;
  -- A colleague's sale is not theirs to read; business totals arrive as an
  -- aggregate instead.
  select count(*) into n from public.sales;
  if n <> 0 then raise exception 'an employee can read a colleague sale, saw %', n; end if;
  select count(*) into n from public.audit_events;
  if n <> 0 then raise exception 'an employee can read the audit log'; end if;
  -- The team list is owner-only, so they see their own place and no one else.
  select count(*) into n from public.memberships;
  if n <> 1 then raise exception 'an employee sees % memberships', n; end if;
  select count(*) into n from public.profiles;
  if n <> 1 then raise exception 'an employee sees % profiles', n; end if;
end $$;
reset role;

-- The catalogue is owner-only for an employee. The grant exists, so the
-- policy filters the row: zero rows change rather than an error, which is the
-- right shape for an update the app should not be offering.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000e';
do $$
declare n integer;
begin
  update public.products set price_paise = 1 where sku = 'AW-1';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'an employee updated % product rows', n; end if;
end $$;

-- Selling is allowed; moving stock between outlets is not.
do $$
declare made_sale uuid;
begin
  made_sale := public.record_sale(
    (select v::uuid from public._fixture where k = 'alpha'),
    (select v::uuid from public._fixture where k = 'alpha_main'),
    jsonb_build_array(
      jsonb_build_object(
        'product_id', (select v::uuid from public._fixture where k = 'widget'),
        'qty', 1
      )
    ),
    'card'
  );

  if made_sale is null then
    raise exception 'the sale was not recorded';
  end if;
  if not exists (select 1 from public.sales where id = made_sale) then
    raise exception 'the employee cannot read back their own sale';
  end if;
  if (select sum(qty_on_hand) from public.product_stock
       where product_id = (select v::uuid from public._fixture where k = 'widget')
         and outlet_id = (select v::uuid from public._fixture where k = 'alpha_main')) <> 9 then
    raise exception 'recording a sale did not move stock';
  end if;
end $$;

do $$
declare succeeded boolean := false;
begin
  begin
    insert into public.stock_movements (business_id, outlet_id, product_id, kind, qty)
    select (select v::uuid from public._fixture where k = 'alpha'),
           (select v::uuid from public._fixture where k = 'alpha_main'),
           p.id, 'transfer_out', -1
      from public.products p where p.sku = 'AW-1';
    succeeded := true;
  exception
    when insufficient_privilege then null;
  end;
  if succeeded then raise exception 'an employee moved stock between outlets'; end if;
end $$;
reset role;

-- The employee proposes, the owner disposes.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000e';
select public.request_product_change(
  (select v::uuid from public._fixture where k = 'alpha'),
  'edit',
  (select v::uuid from public._fixture where k = 'widget'),
  '{"name":"Alpha Widget v2","price_paise":9900}'::jsonb
);
reset role;

insert into public._fixture (k, v)
select 'change_request', id::text from public.change_requests
 where business_id = (select v::uuid from public._fixture where k = 'alpha')
   and status = 'pending';

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
select public.decide_change_request((select v::uuid from public._fixture where k = 'change_request'), true, 'Looks right');
reset role;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000e';
do $$
declare updated public.products;
begin
  select * into updated from public.products where sku = 'AW-1';
  if updated.name <> 'Alpha Widget v2' then
    raise exception 'the approved change was not applied (name is %)', updated.name;
  end if;
  if updated.price_paise <> 9900 then
    raise exception 'the approved price was not applied (price is %)', updated.price_paise;
  end if;
end $$;
reset role;

-- A product and its opening stock arrive as one proposal, and one approval
-- applies both. The database generates the SKU, and the ledger credits the
-- employee who counted the goods rather than the owner who pressed approve.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000e';
do $$
declare refused boolean := false;
begin
  begin
    perform public.request_product_change(
      (select v::uuid from public._fixture where k = 'alpha'),
      'add',
      null,
      '{"name":"Nowhere","opening_qty":2}'::jsonb
    );
  exception when others then
    refused := true;
  end;
  if not refused then
    raise exception 'an opening count with no outlet was accepted';
  end if;
end $$;

select public.request_product_change(
  (select v::uuid from public._fixture where k = 'alpha'),
  'add',
  null,
  jsonb_build_object(
    'name', 'Opening Count Item',
    'unit', 'kg',
    'cost_paise', 3200,
    'price_paise', 5000,
    'opening_outlet', (select v::uuid from public._fixture where k = 'alpha_main'),
    'opening_qty', 6
  )
);
reset role;

insert into public._fixture (k, v)
select 'add_request', id::text from public.change_requests
 where business_id = (select v::uuid from public._fixture where k = 'alpha')
   and kind = 'add' and status = 'pending';

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
select public.decide_change_request((select v::uuid from public._fixture where k = 'add_request'), true, 'Counted');
reset role;

do $$
declare added public.products;
declare moved numeric;
declare credited uuid;
begin
  select * into added from public.products
   where business_id = (select v::uuid from public._fixture where k = 'alpha')
     and name = 'Opening Count Item';
  if not found then
    raise exception 'the approved product was not created';
  end if;
  if added.sku not like 'SKU-%' then
    raise exception 'the database did not generate a SKU (got %)', added.sku;
  end if;
  if added.price_paise <> 5000 or added.cost_paise <> 3200 then
    raise exception 'the proposed prices were not applied';
  end if;

  select coalesce(sum(qty), 0), (array_agg(created_by))[1]
    into moved, credited
    from public.stock_movements
   where product_id = added.id and kind = 'purchase';
  if moved <> 6 then
    raise exception 'the opening stock was not applied (saw %)', moved;
  end if;
  if credited <> '00000000-0000-0000-0000-00000000000e' then
    raise exception 'the opening stock was credited to the wrong person';
  end if;

  select coalesce(sum(qty_on_hand), 0) into moved
    from public.product_stock
   where product_id = added.id
     and outlet_id = (select v::uuid from public._fixture where k = 'alpha_main');
  if moved <> 6 then
    raise exception 'the outlet count does not include the opening stock';
  end if;

  -- The rest of this file asserts business totals that were true before this
  -- block. Removing the product cascades its movement, so the opening stock
  -- does not leak into those numbers.
  delete from public.products where id = added.id;
end $$;

-- ---------------------------------------------------------------------------
-- Stock moves between shops in one action, and the view agrees.
-- ---------------------------------------------------------------------------

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
insert into public.outlets (business_id, name)
values ((select v::uuid from public._fixture where k = 'alpha'), 'Alpha Second');

select public.transfer_stock(
  (select v::uuid from public._fixture where k = 'widget'),
  (select v::uuid from public._fixture where k = 'alpha_main'),
  (select id from public.outlets where name = 'Alpha Second'),
  4,
  'Van run'
);

do $$
declare at_main numeric;
declare at_second numeric;
declare rows_with_transfer integer;
begin
  select coalesce(sum(qty_on_hand), 0) into at_main
    from public.product_stock
   where product_id = (select v::uuid from public._fixture where k = 'widget')
     and outlet_id = (select v::uuid from public._fixture where k = 'alpha_main');
  select coalesce(sum(qty_on_hand), 0) into at_second
    from public.product_stock
   where product_id = (select v::uuid from public._fixture where k = 'widget')
     and outlet_id = (select id from public.outlets where name = 'Alpha Second');

  if at_main <> 5 then raise exception 'source outlet should hold 5, holds %', at_main; end if;
  if at_second <> 4 then raise exception 'destination outlet should hold 4, holds %', at_second; end if;

  select count(*) into rows_with_transfer
    from public.stock_movements
   where transfer_id is not null
     and product_id = (select v::uuid from public._fixture where k = 'widget');
  if rows_with_transfer <> 2 then
    raise exception 'a transfer should be two ledger rows, found %', rows_with_transfer;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Reports: the owner and the employee read the same totals through functions,
-- while neither can read a colleague's sale row.
-- ---------------------------------------------------------------------------

do $$
declare summary record;
declare main_row record;
declare second_row record;
declare top record;
declare trend_rows integer;
begin
  select * into summary
    from public.business_summary(
      (select v::uuid from public._fixture where k = 'alpha'),
      '2000-01-01'::timestamptz,
      '2100-01-01'::timestamptz
    );

  if summary.revenue_paise <> 18500 then
    raise exception 'revenue should be 18500, was %', summary.revenue_paise;
  end if;
  if summary.cogs_paise <> 8000 then
    raise exception 'cost of goods should be 8000, was %', summary.cogs_paise;
  end if;
  if summary.profit_paise <> 10500 then
    raise exception 'profit should be 10500, was %', summary.profit_paise;
  end if;
  if summary.sale_count <> 2 then
    raise exception 'sale count should be 2, was %', summary.sale_count;
  end if;
  if summary.stock_value_paise <> 36000 then
    raise exception 'stock value should be 36000, was %', summary.stock_value_paise;
  end if;

  -- A product with the default reorder point is not low, even with nothing on
  -- hand: zero means no threshold was set. The moment a real threshold exists,
  -- the same product does count.
  insert into public.products (business_id, sku, name, price_paise)
  values (
    (select v::uuid from public._fixture where k = 'alpha'),
    'AW-NOPOINT',
    'No Reorder Point',
    1000
  );

  select * into summary
    from public.business_summary(
      (select v::uuid from public._fixture where k = 'alpha'),
      '2000-01-01'::timestamptz,
      '2100-01-01'::timestamptz
    );
  if summary.low_stock_count <> 0 then
    raise exception 'a product with no reorder point counted as low (saw %)',
      summary.low_stock_count;
  end if;

  update public.products set reorder_point = 1 where sku = 'AW-NOPOINT';

  select * into summary
    from public.business_summary(
      (select v::uuid from public._fixture where k = 'alpha'),
      '2000-01-01'::timestamptz,
      '2100-01-01'::timestamptz
    );
  if summary.low_stock_count <> 1 then
    raise exception 'a product at its reorder point should be low (saw %)',
      summary.low_stock_count;
  end if;

  update public.products set reorder_point = 0 where sku = 'AW-NOPOINT';

  select * into main_row
    from public.outlet_comparison(
      (select v::uuid from public._fixture where k = 'alpha'),
      '2000-01-01'::timestamptz,
      '2100-01-01'::timestamptz
    )
   where outlet_name = 'Alpha Main';

  select * into second_row
    from public.outlet_comparison(
      (select v::uuid from public._fixture where k = 'alpha'),
      '2000-01-01'::timestamptz,
      '2100-01-01'::timestamptz
    )
   where outlet_name = 'Alpha Second';

  if main_row.revenue_paise <> 18500 then
    raise exception 'Alpha Main revenue should be 18500, was %', main_row.revenue_paise;
  end if;
  if second_row.stock_value_paise <> 16000 then
    raise exception 'Alpha Second stock should be 16000, was %', second_row.stock_value_paise;
  end if;
  if main_row.gross_margin_paise <> 10500 then
    raise exception 'Alpha Main margin should be 10500, was %', main_row.gross_margin_paise;
  end if;

  select * into top
    from public.outlet_top_items(
      (select v::uuid from public._fixture where k = 'alpha'),
      '2000-01-01'::timestamptz,
      '2100-01-01'::timestamptz,
      5
    )
   limit 1;

  if top.qty <> 2 then
    raise exception 'the top item should have sold 2 units, was %', top.qty;
  end if;

  select count(*) into trend_rows
    from public.sales_trend((select v::uuid from public._fixture where k = 'alpha'), 12);
  if trend_rows <> 12 then
    raise exception 'the trend should have 12 weeks, had %', trend_rows;
  end if;

  if not exists (
    select 1 from public.business_activity(
      (select v::uuid from public._fixture where k = 'alpha'), 50
    )
  ) then
    raise exception 'the activity feed is empty';
  end if;
end $$;
reset role;

-- An employee reads the same totals but not the owner's feed.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000e';
do $$
declare summary record;
declare mine record;
declare succeeded boolean := false;
begin
  select * into summary
    from public.business_summary(
      (select v::uuid from public._fixture where k = 'alpha'),
      '2000-01-01'::timestamptz,
      '2100-01-01'::timestamptz
    );
  if summary.revenue_paise <> 18500 then
    raise exception 'an employee sees revenue %, expected 18500', summary.revenue_paise;
  end if;

  select * into mine
    from public.my_sales_summary(
      (select v::uuid from public._fixture where k = 'alpha'),
      '2000-01-01'::timestamptz,
      '2100-01-01'::timestamptz
    );
  if mine.revenue_paise <> 9500 then
    raise exception 'an employee own revenue should be 9500, was %', mine.revenue_paise;
  end if;

  begin
    perform 1 from public.business_activity(
      (select v::uuid from public._fixture where k = 'alpha'), 10
    );
    succeeded := true;
  exception
    when raise_exception then null;
  end;
  if succeeded then raise exception 'an employee can read the activity feed'; end if;
end $$;
reset role;

-- An owner cannot use member control as a way to remove another owner.
do $$
declare succeeded boolean := false;
begin
  begin
    perform public.set_member_active(
      (select m.id from public.memberships m
        where m.user_id = '00000000-0000-0000-0000-00000000000a'
          and m.business_id = (select v::uuid from public._fixture where k = 'alpha')),
      false
    );
    succeeded := true;
  exception
    when raise_exception then null;
  end;
  if succeeded then raise exception 'an owner removed themself through member control'; end if;
end $$;
reset role;

-- Deactivating an employee closes the door without touching history.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
select public.set_member_active(
  (select m.id from public.memberships m
    where m.user_id = '00000000-0000-0000-0000-00000000000e'
      and m.business_id = (select v::uuid from public._fixture where k = 'alpha')),
  false
);
reset role;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000e';
do $$
declare n integer;
begin
  select count(*) into n from public.businesses;
  if n <> 0 then raise exception 'a deactivated employee still sees % businesses', n; end if;
end $$;
reset role;

-- ---------------------------------------------------------------------------
-- A second owner: equal rights, and the invariants that protect the business.
-- ---------------------------------------------------------------------------

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
insert into public.business_keys (business_id, role)
values ((select v::uuid from public._fixture where k = 'alpha'), 'owner');
reset role;

insert into public._fixture (k, v)
select 'owner_key', code from public.business_keys
 where business_id = (select v::uuid from public._fixture where k = 'alpha')
   and role = 'owner' and used_at is null;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000b';
select public.redeem_business_key((select v from public._fixture where k = 'owner_key'), 'Bharat');
reset role;

insert into public._fixture (k, v)
select 'owner_request', id::text from public.join_requests
 where business_id = (select v::uuid from public._fixture where k = 'alpha')
   and status = 'pending';

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
select public.decide_join_request((select v::uuid from public._fixture where k = 'owner_request'), true, null);
reset role;

-- Bharat now holds two memberships: his own business and Alpha.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000b';
do $$
declare n integer;
begin
  select count(*) into n from public.businesses;
  if n <> 2 then raise exception 'a co-owner should see both businesses, saw %', n; end if;
end $$;
reset role;

-- With two owners, nobody can delete the business or walk away alone.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
do $$
declare succeeded boolean := false;
begin
  begin
    perform public.delete_business((select v::uuid from public._fixture where k = 'alpha'));
    succeeded := true;
  exception
    when raise_exception then null;
  end;
  if succeeded then raise exception 'a co-owned business was deleted by one owner'; end if;
end $$;
reset role;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
select public.request_leave((select v::uuid from public._fixture where k = 'alpha'));
reset role;

insert into public._fixture (k, v)
select 'leave_request', id::text from public.leave_requests
 where business_id = (select v::uuid from public._fixture where k = 'alpha')
   and status = 'pending';

-- ---------------------------------------------------------------------------
-- A sale cannot take more than the outlet holds.
-- ---------------------------------------------------------------------------

-- It runs last among the shop's own tests because it buys and sells, and the
-- totals above are asserted to the paisa.
--
-- Alpha Main holds five of the widget (ten delivered, one sold, four moved to
-- Alpha Second). A new outlet takes one more, so the same cart is refused in
-- one place and accepted in the other.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
insert into public.outlets (business_id, name)
values ((select v::uuid from public._fixture where k = 'alpha'), 'Alpha Depot');

insert into public.stock_movements (business_id, outlet_id, product_id, kind, qty, unit_cost_paise)
select (select v::uuid from public._fixture where k = 'alpha'),
       o.id,
       (select v::uuid from public._fixture where k = 'widget'),
       'purchase', 1, 4000
  from public.outlets o
 where o.business_id = (select v::uuid from public._fixture where k = 'alpha')
   and o.name = 'Alpha Depot';

do $$
declare main_outlet uuid;
        depot uuid;
        alpha uuid;
        widget uuid;
        message text;
        succeeded boolean := false;
        on_shelf numeric;
begin
  alpha := (select v::uuid from public._fixture where k = 'alpha');
  widget := (select v::uuid from public._fixture where k = 'widget');
  main_outlet := (select v::uuid from public._fixture where k = 'alpha_main');
  select o.id into depot from public.outlets o
   where o.business_id = alpha and o.name = 'Alpha Depot';

  -- Twenty wanted, five on the shelf: refused, and the message says which
  -- product and how many are actually there, so the counter can act on it.
  begin
    perform public.record_sale(
      alpha,
      main_outlet,
      jsonb_build_array(jsonb_build_object('product_id', widget, 'qty', 20)),
      'cash'
    );
    succeeded := true;
  exception
    when raise_exception then
      message := sqlerrm;
      if message not like '%Alpha Widget%' then
        raise exception 'the refusal does not name the product: %', message;
      end if;
      if message not like '%5%' then
        raise exception 'the refusal does not say what is there: %', message;
      end if;
  end;
  if succeeded then raise exception 'a sale took more than the outlet held'; end if;

  -- The refused sale wrote nothing at all: not the movement, not the cart line,
  -- not the sale row it had begun to build.
  select coalesce(sum(m.qty), 0) into on_shelf
    from public.stock_movements m
   where m.product_id = widget and m.outlet_id = main_outlet;
  if on_shelf <> 5 then
    raise exception 'a refused sale moved stock (shelf is now %)', on_shelf;
  end if;
  if exists (
    select 1 from public.sales s
     where s.outlet_id = main_outlet and s.total_paise = 0
  ) then
    raise exception 'a refused sale left a sale row behind';
  end if;

  -- The one unit sells where it is: the guard is about the shelf, not the cart.
  perform public.record_sale(
    alpha,
    depot,
    jsonb_build_array(jsonb_build_object('product_id', widget, 'qty', 1)),
    'upi'
  );
  select coalesce(sum(m.qty), 0) into on_shelf
    from public.stock_movements m
   where m.product_id = widget and m.outlet_id = depot;
  if on_shelf <> 0 then
    raise exception 'the sale did not leave the depot (shelf is now %)', on_shelf;
  end if;
end $$;
reset role;

-- ---------------------------------------------------------------------------
-- The developer: nothing without the table, everything with it, always logged.
-- ---------------------------------------------------------------------------

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000d';
do $$
declare succeeded boolean := false;
begin
  begin
    perform public.admin_business_directory();
    succeeded := true;
  exception
    when raise_exception then null;
  end;
  if succeeded then raise exception 'a non-administrator opened the directory'; end if;
end $$;
reset role;

insert into public.platform_admins (user_id)
values ('00000000-0000-0000-0000-00000000000d');

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000d';
do $$
declare n integer;
begin
  if not public.am_i_platform_admin() then
    raise exception 'the administrator flag is not visible to itself';
  end if;
  -- Scoped to the two businesses this file created: a project that already has
  -- real shops would otherwise change the count and fail a test that is about
  -- access, not about arithmetic.
  select count(*) into n
    from public.admin_business_directory() d
   where d.name in ('Alpha', 'Beta');
  if n <> 2 then raise exception 'the directory should list 2 businesses, saw %', n; end if;
  select count(*) into n from public.admin_leave_requests();
  if n <> 1 then raise exception 'the leave queue should hold 1 request, saw %', n; end if;
end $$;

select public.admin_decide_leave((select v::uuid from public._fixture where k = 'leave_request'), true, 'Approved');
reset role;

-- The log is not readable through a policy; this is the migration owner's
-- view, standing in for the fact that the row exists.
do $$
begin
  if not exists (select 1 from public.audit_events where action = 'admin.directory_viewed') then
    raise exception 'administrator reads are not audited';
  end if;
end $$;

-- A cancelled sale returns its stock, drops out of the totals, stays marked
-- cancelled, and leaves a cancellation entry in the activity.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000b';
do $$
declare
  alpha uuid := (select v::uuid from public._fixture where k = 'alpha');
  main_outlet uuid := (select v::uuid from public._fixture where k = 'alpha_main');
  widget uuid := (select v::uuid from public._fixture where k = 'widget');
  before_shelf numeric;
  after_sale numeric;
  after_cancel numeric;
  baseline record;
  after record;
  made uuid;
  refused boolean := false;
begin
  select coalesce(sum(qty), 0) into before_shelf
    from public.stock_movements
   where product_id = widget and outlet_id = main_outlet;
  select * into baseline
    from public.business_summary(alpha, '2000-01-01'::timestamptz, '2100-01-01'::timestamptz);

  made := public.record_sale(
    alpha,
    main_outlet,
    jsonb_build_array(jsonb_build_object('product_id', widget, 'qty', 2)),
    'cash'
  );

  select coalesce(sum(qty), 0) into after_sale
    from public.stock_movements
   where product_id = widget and outlet_id = main_outlet;
  if after_sale <> before_shelf - 2 then
    raise exception 'the test sale did not take two (shelf is %)', after_sale;
  end if;

  perform public.cancel_sale(made);

  select coalesce(sum(qty), 0) into after_cancel
    from public.stock_movements
   where product_id = widget and outlet_id = main_outlet;
  if after_cancel <> before_shelf then
    raise exception 'cancelling did not restore stock (shelf is %)', after_cancel;
  end if;

  if (select count(*)
        from public.stock_movements
       where product_id = widget
         and outlet_id = main_outlet
         and kind = 'return'
         and qty = 2
         and note = 'Sale cancelled') <> 1 then
    raise exception 'cancelling did not write one return movement';
  end if;

  select * into after
    from public.business_summary(alpha, '2000-01-01'::timestamptz, '2100-01-01'::timestamptz);
  if after.revenue_paise <> baseline.revenue_paise
     or after.cogs_paise <> baseline.cogs_paise
     or after.sale_count <> baseline.sale_count
     or after.items_sold <> baseline.items_sold then
    raise exception 'a cancelled sale stayed in the totals';
  end if;

  if not exists (
    select 1 from public.sales
     where id = made and cancelled_at is not null and cancelled_by = auth.uid()
  ) then
    raise exception 'the sale was not marked cancelled';
  end if;

  if not exists (
    select 1 from public.audit_events
     where action = 'sale.cancelled' and subject = made::text
  ) then
    raise exception 'the cancellation was not audited';
  end if;

  if not exists (
    select 1 from public.business_activity(alpha, 100)
     where action = 'sale.cancelled' and detail ->> 'sale_id' = made::text
  ) then
    raise exception 'the owner activity feed does not log the cancellation';
  end if;

  if not exists (
    select 1 from public.recent_sales(alpha, 50)
     where sale_id = made and event_kind = 'cancelled'
  ) then
    raise exception 'the dashboard activity does not show the cancellation';
  end if;

  begin
    perform public.cancel_sale(made);
  exception
    when raise_exception then refused := true;
  end;
  if not refused then
    raise exception 'a cancelled sale was cancelled twice';
  end if;
end $$;
reset role;

-- Asha left Alpha; her access is gone, her history is not.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000a';
do $$
declare n integer;
begin
  select count(*) into n from public.businesses;
  if n <> 0 then raise exception 'a departed owner still sees % businesses', n; end if;
  select count(*) into n from public.products;
  if n <> 0 then raise exception 'a departed owner still sees products'; end if;
end $$;
reset role;

do $$
declare n integer;
begin
  select count(*) into n from public.products
   where business_id = (select v::uuid from public._fixture where k = 'alpha')
     and sku = 'AW-1';
  if n <> 1 then raise exception 'leaving erased the product history'; end if;
  select count(*) into n from public.sales where total_paise = 9500;
  if n < 1 then raise exception 'leaving erased the sales history'; end if;
end $$;

-- ---------------------------------------------------------------------------
-- Deleting a business: only a sole owner, and it archives rather than erases.
-- ---------------------------------------------------------------------------

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-00000000000b';
select public.delete_business((select v::uuid from public._fixture where k = 'beta'));
do $$
declare n integer;
begin
  select count(*) into n from public.businesses;
  if n <> 1 then raise exception 'a deleted business is still listed (saw %)', n; end if;
end $$;
reset role;

do $$
declare archived timestamptz;
begin
  select deleted_at into archived from public.businesses where name = 'Beta';
  if archived is null then raise exception 'the business row was erased, not archived'; end if;
end $$;

-- ---------------------------------------------------------------------------
-- Finance: bill numbers, customers/udhaar, suppliers/purchases/expenses, and
-- restricted movement kinds. A fresh business per finance test keeps the
-- earlier Alpha totals untouched.
-- ---------------------------------------------------------------------------

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000f1', 'fiza@example.test'),
  ('00000000-0000-0000-0000-0000000000f2', 'farhan@example.test'),
  ('00000000-0000-0000-0000-0000000000f3', 'gita@example.test');

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f1';
select public.create_business('Finance Test Co f1', 'Fiza', 'Finance Main f1');
reset role;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f3';
select public.create_business('Other Test Co f3', 'Gita', 'Other Main f3');
reset role;

insert into public._fixture (k, v)
select 'fin_business', id::text from public.businesses where name = 'Finance Test Co f1'
union all
select 'fin_outlet', o.id::text
  from public.outlets o join public.businesses b on b.id = o.business_id
 where b.name = 'Finance Test Co f1' and o.name = 'Finance Main f1'
union all
select 'other_business', id::text from public.businesses where name = 'Other Test Co f3'
union all
select 'other_outlet', o.id::text
  from public.outlets o join public.businesses b on b.id = o.business_id
 where b.name = 'Other Test Co f3' and o.name = 'Other Main f3';

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f1';
insert into public.products (business_id, sku, name, category, cost_paise, price_paise)
values
  ((select v::uuid from public._fixture where k = 'fin_business'), 'FIN-W', 'Finance Widget', 'Tools', 4000, 9000),
  ((select v::uuid from public._fixture where k = 'fin_business'), 'FIN-G', 'Finance Gadget', 'Tools', 1000, 5000);
insert into public.stock_movements (business_id, outlet_id, product_id, kind, qty, unit_cost_paise)
select (select v::uuid from public._fixture where k = 'fin_business'),
       (select v::uuid from public._fixture where k = 'fin_outlet'),
       p.id,
       'purchase',
       case p.sku when 'FIN-W' then 200 else 80 end,
       p.cost_paise
  from public.products p
 where p.business_id = (select v::uuid from public._fixture where k = 'fin_business')
   and p.sku in ('FIN-W', 'FIN-G');
reset role;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f3';
insert into public.products (business_id, sku, name, cost_paise, price_paise)
values ((select v::uuid from public._fixture where k = 'other_business'), 'OTH-1', 'Other Widget', 100, 200);
reset role;

insert into public._fixture (k, v)
select 'fin_widget', id::text from public.products
 where business_id = (select v::uuid from public._fixture where k = 'fin_business') and sku = 'FIN-W'
union all
select 'fin_gadget', id::text from public.products
 where business_id = (select v::uuid from public._fixture where k = 'fin_business') and sku = 'FIN-G';

-- Farhan joins Finance Co as an employee through the normal key flow.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f1';
insert into public.business_keys (business_id, role)
values ((select v::uuid from public._fixture where k = 'fin_business'), 'employee');
reset role;

insert into public._fixture (k, v)
select 'fin_key', code from public.business_keys
 where business_id = (select v::uuid from public._fixture where k = 'fin_business')
   and role = 'employee' and used_at is null
 order by created_at desc limit 1;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f2';
select public.redeem_business_key((select v from public._fixture where k = 'fin_key'), 'Farhan');
reset role;

insert into public._fixture (k, v)
select 'fin_join', id::text from public.join_requests
 where business_id = (select v::uuid from public._fixture where k = 'fin_business')
   and user_id = '00000000-0000-0000-0000-0000000000f2'
   and status = 'pending'
 order by requested_at desc limit 1;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f1';
select public.decide_join_request((select v::uuid from public._fixture where k = 'fin_join'), true, null);
reset role;

-- Bill numbers, old 4-arg record_sale, customers, credit sale with deposit.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f2';
do $$
declare
  biz uuid := (select v::uuid from public._fixture where k = 'fin_business');
  outlet uuid := (select v::uuid from public._fixture where k = 'fin_outlet');
  widget uuid := (select v::uuid from public._fixture where k = 'fin_widget');
  gadget uuid := (select v::uuid from public._fixture where k = 'fin_gadget');
  s1 uuid;
  s2 uuid;
  s_old1 uuid;
  s_old2 uuid;
  s_dep uuid;
  s_nodep uuid;
  c1 uuid;
  c2 uuid;
  rec public.sales;
  cust public.customers;
  today_local date;
  prefix text;
  n integer;
  refused boolean := false;
begin
  today_local := (now() at time zone 'Asia/Kolkata')::date;
  prefix := to_char(today_local, 'DDMMYY');

  -- The old 4-argument call still works and now gets a bill number.
  s1 := public.record_sale(
    biz, outlet,
    jsonb_build_array(jsonb_build_object('product_id', widget, 'qty', 1)),
    'cash'
  );
  s2 := public.record_sale(
    biz, outlet,
    jsonb_build_array(jsonb_build_object('product_id', widget, 'qty', 1)),
    'upi'
  );

  select * into rec from public.sales where id = s1;
  if rec.bill_no <> (prefix || '001') or rec.bill_sequence <> 1 or rec.bill_date <> today_local then
    raise exception 'first bill number was % / % / %', rec.bill_no, rec.bill_sequence, rec.bill_date;
  end if;
  if rec.total_paise <> 9000 or rec.payment_method <> 'cash' then
    raise exception 'old record_sale did not store the sale as before';
  end if;
  select * into rec from public.sales where id = s2;
  if rec.bill_no <> (prefix || '002') or rec.bill_sequence <> 2 then
    raise exception 'second bill number was % / %', rec.bill_no, rec.bill_sequence;
  end if;
  if not exists (
    select 1 from public.sale_balances
     where sale_id = s1 and payment_status = 'paid' and outstanding_paise = 0 and paid_paise = 9000
  ) then
    raise exception 'a paid legacy sale is not marked paid';
  end if;
  if not exists (
    select 1 from public.recent_sales(biz, 20)
     where sale_id = s1 and bill_no = (prefix || '001') and payment_status = 'paid'
       and outstanding_paise = 0 and paid_paise = 9000
  ) then
    raise exception 'recent_sales is missing bill/payment columns';
  end if;

  -- Cancelling keeps the bill number; its activity row is cancelled/zero.
  perform public.cancel_sale(s2);
  select * into rec from public.sales where id = s2;
  if rec.cancelled_at is null or rec.bill_no <> (prefix || '002') or rec.bill_sequence <> 2 then
    raise exception 'cancelling changed the bill identity';
  end if;
  if not exists (
    select 1 from public.recent_sales(biz, 20)
     where sale_id = s2 and event_kind = 'cancelled' and payment_status = 'cancelled'
       and outstanding_paise = 0
  ) then
    raise exception 'cancellation event did not carry cancelled status';
  end if;

  -- sold_at determines the local date: 20:00 UTC is the next day in IST.
  insert into public.sales (business_id, outlet_id, total_paise, payment_method, sold_at, created_by)
  values (biz, outlet, 0, 'cash', '2025-01-15 20:00:00+00', auth.uid())
  returning id into s_old1;
  select * into rec from public.sales where id = s_old1;
  if rec.bill_date <> date '2025-01-16' or rec.bill_no <> '160125001' or rec.bill_sequence <> 1 then
    raise exception 'timezone bill date was % / % / %', rec.bill_date, rec.bill_no, rec.bill_sequence;
  end if;
  insert into public.sales (business_id, outlet_id, total_paise, payment_method, sold_at, created_by)
  values (biz, outlet, 0, 'cash', '2025-01-15 21:00:00+00', auth.uid())
  returning id into s_old2;
  select * into rec from public.sales where id = s_old2;
  if rec.bill_no <> '160125002' or rec.bill_sequence <> 2 then
    raise exception 'second local-day bill was % / %', rec.bill_no, rec.bill_sequence;
  end if;

  -- Customer creation trims, normalises phone, and reuses active phone.
  c1 := public.create_customer(biz, '  Ravi Kumar  ', '+91 98765 43210');
  if c1 is null then raise exception 'customer was not created'; end if;
  c2 := public.create_customer(biz, 'Ravi Again', '9876543210');
  if c2 <> c1 then raise exception 'same active phone created a second customer'; end if;
  select * into cust from public.customers where id = c1;
  if cust.name <> 'Ravi Kumar' or cust.phone <> '9876543210' or not cust.active then
    raise exception 'customer was not stored cleanly (% / %)', cust.name, cust.phone;
  end if;
  refused := false;
  begin
    perform public.create_customer(
      (select v::uuid from public._fixture where k = 'other_business'), 'Intruder', null
    );
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'a non-member created a customer'; end if;

  -- Credit sale with deposit: charge + deposit payment, idempotent replay.
  s_dep := public.record_sale(
    biz, outlet,
    jsonb_build_array(jsonb_build_object('product_id', widget, 'qty', 2)),
    'credit', c1, null, 5000, '10000000-0000-0000-0000-000000000001'::uuid
  );
  select * into rec from public.sales where id = s_dep;
  if rec.total_paise <> 18000 or rec.customer_id <> c1 or rec.customer_name <> 'Ravi Kumar'
     or rec.payment_method <> 'credit'
     or rec.client_request_id <> '10000000-0000-0000-0000-000000000001' then
    raise exception 'credit sale header is wrong';
  end if;
  if rec.bill_no <> (prefix || '003') or rec.bill_sequence <> 3 then
    raise exception 'cancelled number was reused (got % / %)', rec.bill_no, rec.bill_sequence;
  end if;
  select count(*) into n from public.customer_ledger;
  if n <> 0 then raise exception 'an employee read the customer ledger directly'; end if;
  if not exists (
    select 1 from public.customer_payments
     where business_id = biz and customer_id = c1 and amount_paise = 5000
       and kind = 'payment' and method = 'cash'
  ) then
    raise exception 'deposit payment was not recorded with its default method';
  end if;
  refused := false;
  begin
    perform public.record_sale(
      biz, outlet,
      jsonb_build_array(jsonb_build_object('product_id', gadget, 'qty', 1)),
      'credit', c1, null, 1000, '10000000-0000-0000-0000-000000000011'::uuid,
      'cheque'
    );
  exception when raise_exception then
    if sqlerrm not like '%cash, UPI, card, bank or other%' then
      raise exception 'invalid deposit method message was unclear: %', sqlerrm;
    end if;
    refused := true;
  end;
  if not refused then raise exception 'an invalid deposit method was accepted'; end if;
  if public.record_sale(
    biz, outlet,
    jsonb_build_array(jsonb_build_object('product_id', widget, 'qty', 2)),
    'credit', c1, null, 5000, '10000000-0000-0000-0000-000000000001'::uuid
  ) <> s_dep then
    raise exception 'credit sale replay returned a different id';
  end if;
  select count(*) into n from public.sales
   where business_id = biz and client_request_id = '10000000-0000-0000-0000-000000000001';
  if n <> 1 then raise exception 'credit sale replay created % sales', n; end if;
  select count(*) into n from public.customer_payments
   where business_id = biz and client_request_id = '10000000-0000-0000-0000-000000000001';
  if n <> 1 then raise exception 'credit sale replay created % deposit payments', n; end if;

  -- Credit needs a customer and must leave a balance due.
  refused := false;
  begin
    perform public.record_sale(
      biz, outlet,
      jsonb_build_array(jsonb_build_object('product_id', gadget, 'qty', 1)),
      'credit', null, null, null, '10000000-0000-0000-0000-000000000009'::uuid
    );
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'a credit sale without a customer was accepted'; end if;
  refused := false;
  begin
    perform public.record_sale(
      biz, outlet,
      jsonb_build_array(jsonb_build_object('product_id', gadget, 'qty', 1)),
      'credit', c1, null, 5000, '10000000-0000-0000-0000-000000000010'::uuid
    );
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'a fully-paid credit sale was accepted'; end if;

  -- Second credit sale with no deposit.
  s_nodep := public.record_sale(
    biz, outlet,
    jsonb_build_array(jsonb_build_object('product_id', gadget, 'qty', 1)),
    'credit', c1, 'Ravi Kumar', null, '10000000-0000-0000-0000-000000000002'::uuid
  );
  select * into rec from public.sales where id = s_nodep;
  if rec.total_paise <> 5000 or rec.customer_id <> c1 or rec.payment_method <> 'credit' then
    raise exception 'second credit sale header is wrong';
  end if;
end $$;
reset role;

-- Make FIFO order deterministic inside this single test transaction.
update public.sales
   set sold_at = '2026-01-10 10:00:00+00'
 where business_id = (select v::uuid from public._fixture where k = 'fin_business')
   and client_request_id = '10000000-0000-0000-0000-000000000001';
update public.sales
   set sold_at = '2026-01-11 10:00:00+00'
 where business_id = (select v::uuid from public._fixture where k = 'fin_business')
   and client_request_id = '10000000-0000-0000-0000-000000000002';

insert into public._fixture (k, v)
select 'fin_customer', id::text from public.customers
 where business_id = (select v::uuid from public._fixture where k = 'fin_business')
   and phone = '9876543210';

-- The bill immutability guard refuses rewriting the identity columns.
do $$
declare
  v_sale uuid;
  v_bill text;
  refused boolean := false;
begin
  select id, bill_no into v_sale, v_bill
    from public.sales
   where business_id = (select v::uuid from public._fixture where k = 'fin_business')
     and client_request_id = '10000000-0000-0000-0000-000000000001';
  begin
    update public.sales set bill_no = 'HACK' where id = v_sale;
  exception when others then refused := true;
  end;
  if not refused then raise exception 'a bill number was updated'; end if;
  if (select bill_no from public.sales where id = v_sale) <> v_bill then
    raise exception 'the guarded bill number changed';
  end if;
end $$;

-- Customer payments: FIFO, overpay refusal, specific bill payment, cancellation.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f2';
do $$
declare
  biz uuid := (select v::uuid from public._fixture where k = 'fin_business');
  outlet uuid := (select v::uuid from public._fixture where k = 'fin_outlet');
  widget uuid := (select v::uuid from public._fixture where k = 'fin_widget');
  gadget uuid := (select v::uuid from public._fixture where k = 'fin_gadget');
  cust uuid := (select v::uuid from public._fixture where k = 'fin_customer');
  s1 uuid;
  s2 uuid;
  s3 uuid;
  s4 uuid;
  p1 uuid;
  p2 uuid;
  n integer;
  refused boolean := false;
begin
  select id into s1 from public.sales
   where business_id = biz and client_request_id = '10000000-0000-0000-0000-000000000001';
  select id into s2 from public.sales
   where business_id = biz and client_request_id = '10000000-0000-0000-0000-000000000002';

  -- FIFO payment 15000: 13000 clears s1, 2000 goes to s2.
  p1 := public.record_customer_payment(
    biz, cust, 15000, 'cash', outlet, null, 'FIFO collection',
    '20000000-0000-0000-0000-000000000001'::uuid
  );
  if p1 is null then raise exception 'customer payment was not recorded'; end if;
  if public.record_customer_payment(
    biz, cust, 15000, 'cash', outlet, null, 'FIFO collection',
    '20000000-0000-0000-0000-000000000001'::uuid
  ) <> p1 then
    raise exception 'payment replay returned a different id';
  end if;
  select count(*) into n from public.customer_payments
   where business_id = biz and client_request_id = '20000000-0000-0000-0000-000000000001';
  if n <> 1 then raise exception 'payment replay created % rows', n; end if;
  if exists (
    select 1 from public.customer_bills(cust)
     where sale_id = s1 and (payment_status <> 'paid' or outstanding_paise <> 0 or paid_paise <> 18000)
  ) then
    raise exception 'FIFO did not clear the oldest bill first';
  end if;
  if exists (
    select 1 from public.customer_bills(cust)
     where sale_id = s2
       and (payment_status <> 'partially_paid' or outstanding_paise <> 3000 or paid_paise <> 2000)
  ) then
    raise exception 'FIFO did not partly pay the second bill';
  end if;
  if not exists (
    select 1 from public.sale_balances
     where sale_id = s1 and payment_status = 'paid' and outstanding_paise = 0
  ) or not exists (
    select 1 from public.sale_balances
     where sale_id = s2 and payment_status = 'partially_paid' and outstanding_paise = 3000
  ) then
    raise exception 'employee sale_balances is not accurate';
  end if;
  if (select outstanding_paise from public.customer_balances where customer_id = cust) <> 3000 then
    raise exception 'employee customer_balances is not accurate (% )',
      (select outstanding_paise from public.customer_balances where customer_id = cust);
  end if;

  -- Overpaying a paid bill or the whole balance is refused.
  refused := false;
  begin
    perform public.record_customer_payment(biz, cust, 1, 'cash', outlet, s1, 'over', null);
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'a paid bill accepted another payment'; end if;
  refused := false;
  begin
    perform public.record_customer_payment(biz, cust, 3500, 'cash', outlet, null, 'over', null);
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'an overpayment was accepted'; end if;
  select count(*) into n from public.customer_payments where business_id = biz;
  if n <> 2 then raise exception 'refused payments left rows behind (saw %)', n; end if;

  -- Specific bill payment of 1000 leaves s2 at 2000 outstanding.
  p2 := public.record_customer_payment(biz, cust, 1000, 'upi', outlet, s2, 'specific', null);
  if p2 is null then raise exception 'specific bill payment was not recorded'; end if;
  if not exists (
    select 1 from public.customer_bills(cust)
     where sale_id = s2 and payment_status = 'partially_paid'
       and outstanding_paise = 2000 and paid_paise = 3000
  ) then
    raise exception 'specific bill payment left the wrong balance';
  end if;

  -- Seller can cancel their own unpaid credit sale; reversal zeroes it.
  s3 := public.record_sale(
    biz, outlet,
    jsonb_build_array(jsonb_build_object('product_id', gadget, 'qty', 1)),
    'credit', cust, null, null, '10000000-0000-0000-0000-000000000003'::uuid
  );
  perform public.cancel_sale(s3);
  if not exists (
    select 1 from public.sales where id = s3 and cancelled_at is not null and cancelled_by = auth.uid()
  ) then
    raise exception 'seller could not cancel an unpaid credit sale';
  end if;
  if not exists (
    select 1 from public.recent_sales(biz, 50)
     where sale_id = s3 and event_kind = 'cancelled'
       and payment_status = 'cancelled' and outstanding_paise = 0
  ) then
    raise exception 'cancelled credit sale did not become cancelled in activity';
  end if;
  refused := false;
  begin
    perform public.cancel_sale(s3);
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'a sale was cancelled twice'; end if;

  -- With a customer payment recorded, a bill cannot be cancelled until the
  -- payment is refunded or adjusted; an unpaid credit bill still cancels.
  s4 := public.record_sale(
    biz, outlet,
    jsonb_build_array(jsonb_build_object('product_id', widget, 'qty', 1)),
    'credit', cust, null, 1000, '10000000-0000-0000-0000-000000000004'::uuid,
    'upi'
  );
  refused := false;
  begin
    perform public.cancel_sale(s4);
  exception when raise_exception then
    if sqlerrm <> 'This bill has a payment recorded. Refund or adjust the payment before cancelling.' then
      raise exception 'partial bill cancel message was unclear: %', sqlerrm;
    end if;
    refused := true;
  end;
  if not refused then raise exception 'a seller cancelled a sale with customer payments'; end if;
  if not exists (select 1 from public.sales where id = s4 and cancelled_at is null) then
    raise exception 'the refused cancellation changed the sale';
  end if;
end $$;
reset role;

-- Owner reads balances and cancels the paid credit sale.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f1';
do $$
declare
  biz uuid := (select v::uuid from public._fixture where k = 'fin_business');
  cust uuid := (select v::uuid from public._fixture where k = 'fin_customer');
  s1 uuid;
  s2 uuid;
  s4 uuid;
  n integer;
  refused boolean := false;
begin
  select id into s1 from public.sales
   where business_id = biz and client_request_id = '10000000-0000-0000-0000-000000000001';
  select id into s2 from public.sales
   where business_id = biz and client_request_id = '10000000-0000-0000-0000-000000000002';
  select id into s4 from public.sales
   where business_id = biz and client_request_id = '10000000-0000-0000-0000-000000000004';

  if not exists (
    select 1 from public.customer_payments
     where business_id = biz and customer_id = cust and amount_paise = 1000
       and method = 'upi'
  ) then
    raise exception 'deposit method was not stored';
  end if;

  if not exists (
    select 1 from public.sale_balances
     where sale_id = s1 and payment_status = 'paid' and paid_paise = 18000 and outstanding_paise = 0
  ) then
    raise exception 'owner sale_balances is wrong for s1';
  end if;
  if not exists (
    select 1 from public.sale_balances
     where sale_id = s2 and payment_status = 'partially_paid'
       and paid_paise = 3000 and outstanding_paise = 2000
  ) then
    raise exception 'owner sale_balances is wrong for s2';
  end if;
  if (select outstanding_paise from public.customer_balances where customer_id = cust) <> 10000 then
    raise exception 'customer balance before cancellation was %',
      (select outstanding_paise from public.customer_balances where customer_id = cust);
  end if;
  if (select coalesce(sum(amount_paise), 0) from public.customer_ledger where sale_id = s2) <> 2000 then
    raise exception 's2 ledger sum is not 2000';
  end if;
  if (select count(*) from public.customer_ledger where sale_id = s2 and kind = 'payment') <> 2 then
    raise exception 's2 should have two payment ledger rows';
  end if;

  -- Even an owner cannot cancel a credit bill that already took a payment.
  refused := false;
  begin
    perform public.cancel_sale(s4);
  exception when raise_exception then
    if sqlerrm <> 'This bill has a payment recorded. Refund or adjust the payment before cancelling.' then
      raise exception 'paid bill cancel message was unclear: %', sqlerrm;
    end if;
    refused := true;
  end;
  if not refused then raise exception 'an owner cancelled a paid credit sale'; end if;
  if not exists (
    select 1 from public.sales where id = s4 and cancelled_at is null
  ) then
    raise exception 'the refused owner cancellation changed the sale';
  end if;
  if not exists (
    select 1 from public.sale_balances
     where sale_id = s4 and payment_status = 'partially_paid'
       and outstanding_paise = 8000 and paid_paise = 1000
  ) then
    raise exception 'refused cancellation changed the paid sale balance';
  end if;
  select count(*) into n from public.customer_ledger
   where sale_id = s4 and kind = 'reversal';
  if n <> 0 then raise exception 'refused cancellation wrote % reversals', n; end if;
  if (select outstanding_paise from public.customer_balances where customer_id = cust) <> 10000 then
    raise exception 'cancelled paid bill distorted customer balance (got %)',
      (select outstanding_paise from public.customer_balances where customer_id = cust);
  end if;
  if not exists (
    select 1 from public.customer_bills(cust)
     where sale_id = s2 and outstanding_paise = 2000 and payment_status = 'partially_paid'
  ) then
    raise exception 'customer_bills is wrong for the remaining bill';
  end if;
  if not exists (
    select 1 from public.customer_bills(cust)
     where sale_id = s4 and outstanding_paise = 8000 and payment_status = 'partially_paid'
  ) then
    raise exception 'customer_bills is wrong for the paid bill after refusal';
  end if;
  if not exists (select 1 from public.audit_events where business_id = biz and action = 'payment.received')
     or not exists (select 1 from public.audit_events where business_id = biz and action = 'sale.credit')
     or not exists (select 1 from public.audit_events where business_id = biz and action = 'customer.created') then
    raise exception 'customer/payment audit rows missing';
  end if;
  if exists (
    select 1 from public.audit_events
     where business_id = biz and action = 'sale.cancelled' and subject = s4::text
  ) then
    raise exception 'refused cancellation wrote an audit row';
  end if;
  update public.businesses set timezone = 'Asia/Kolkata' where id = biz;
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'owner could not update the business timezone'; end if;
end $$;
reset role;

-- Suppliers, purchases, supplier payments and voiding.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f2';
do $$
declare
  biz uuid := (select v::uuid from public._fixture where k = 'fin_business');
  outlet uuid := (select v::uuid from public._fixture where k = 'fin_outlet');
  widget uuid := (select v::uuid from public._fixture where k = 'fin_widget');
  gadget uuid := (select v::uuid from public._fixture where k = 'fin_gadget');
  sup uuid;
  pur uuid;
  pay uuid;
  n integer;
  refused boolean := false;
begin
  sup := public.create_supplier(
    biz, '  Acme Traders ', '9998887776', 'acme@example.test', 'Main Road'
  );
  if sup is null then raise exception 'supplier was not created'; end if;
  if not exists (
    select 1 from public.suppliers
     where id = sup and name = 'Acme Traders' and phone = '9998887776'
       and email = 'acme@example.test' and address = 'Main Road' and active
  ) then
    raise exception 'supplier was not stored cleanly';
  end if;

  pur := public.record_purchase(
    p_business => biz,
    p_supplier => sup,
    p_lines => jsonb_build_array(
      jsonb_build_object('product_id', widget, 'outlet_id', outlet, 'qty', 10, 'unit_cost_paise', 4100),
      jsonb_build_object('product_id', gadget, 'outlet_id', outlet, 'qty', 5, 'unit_cost_paise', 1000)
    ),
    p_invoice_no => 'INV-100',
    p_adjustment_paise => 500,
    p_paid_now_paise => 16500,
    p_payment_method => 'cash',
    p_note => 'Stock refill',
    p_client_request_id => '40000000-0000-0000-0000-000000000001'::uuid
  );
  if pur is null then raise exception 'purchase was not recorded'; end if;
  if not exists (
    select 1 from public.purchases
     where id = pur and lines_total_paise = 46000 and adjustment_paise = 500
       and total_paise = 46500 and invoice_no = 'INV-100'
  ) then
    raise exception 'purchase totals are wrong';
  end if;
  if (select count(*) from public.purchase_items where purchase_id = pur) <> 2 then
    raise exception 'purchase did not store two lines';
  end if;
  if (select sum(line_total_paise) from public.purchase_items where purchase_id = pur) <> 46000 then
    raise exception 'purchase line totals are wrong';
  end if;
  select count(*) into n
    from public.purchase_items pi
    join public.stock_movements m on m.id = pi.stock_movement_id
   where pi.purchase_id = pur and m.kind = 'purchase' and m.qty > 0 and m.note = 'Purchase';
  if n <> 2 then raise exception 'purchase linked % stock movements', n; end if;
  if not exists (select 1 from public.products where id = widget and cost_paise = 4000)
     or not exists (select 1 from public.products where id = gadget and cost_paise = 1000) then
    raise exception 'recording a purchase mutated catalogue cost';
  end if;
  if not exists (
    select 1 from public.purchase_balances
     where purchase_id = pur and status = 'partly_paid'
       and paid_paise = 16500 and balance_paise = 30000
  ) then
    raise exception 'purchase balance is wrong';
  end if;
  if not exists (
    select 1 from public.supplier_balances
     where supplier_id = sup and billed_paise = 46500 and paid_paise = 16500
       and outstanding_paise = 30000 and open_bill_count = 1
  ) then
    raise exception 'supplier balance is wrong';
  end if;

  -- Idempotent replay does not duplicate the purchase, items or payment.
  if public.record_purchase(
    p_business => biz, p_supplier => sup,
    p_lines => jsonb_build_array(
      jsonb_build_object('product_id', widget, 'outlet_id', outlet, 'qty', 10, 'unit_cost_paise', 4100),
      jsonb_build_object('product_id', gadget, 'outlet_id', outlet, 'qty', 5, 'unit_cost_paise', 1000)
    ),
    p_invoice_no => 'INV-100', p_adjustment_paise => 500, p_paid_now_paise => 16500,
    p_payment_method => 'cash', p_note => 'Stock refill',
    p_client_request_id => '40000000-0000-0000-0000-000000000001'::uuid
  ) <> pur then
    raise exception 'purchase replay returned a different id';
  end if;
  if (select count(*) from public.purchase_items where purchase_id = pur) <> 2 then
    raise exception 'purchase replay duplicated lines';
  end if;
  select count(*) into n from public.supplier_payments where purchase_id = pur;
  if n <> 1 then raise exception 'purchase replay duplicated the payment (saw %)', n; end if;

  refused := false;
  begin
    perform public.record_purchase(
      p_business => biz, p_supplier => sup,
      p_lines => jsonb_build_array(
        jsonb_build_object('product_id', widget, 'outlet_id', outlet, 'qty', 1, 'unit_cost_paise', 4100)
      ),
      p_invoice_no => ' inv-100 ',
      p_client_request_id => '40000000-0000-0000-0000-000000000002'::uuid
    );
  exception when raise_exception then
    if sqlerrm not like '%invoice%' then
      raise exception 'duplicate invoice message was unclear: %', sqlerrm;
    end if;
    refused := true;
  end;
  if not refused then raise exception 'a duplicate invoice was accepted'; end if;

  refused := false;
  begin
    perform public.record_purchase(
      p_business => biz, p_supplier => sup,
      p_lines => jsonb_build_array(
        jsonb_build_object('product_id', widget, 'outlet_id', outlet, 'qty', 1, 'unit_cost_paise', 4100)
      ),
      p_invoice_no => 'INV-OVER',
      p_paid_now_paise => 50000,
      p_client_request_id => '40000000-0000-0000-0000-000000000003'::uuid
    );
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'paid_now above total was accepted'; end if;

  select id into pay from public.supplier_payments
   where purchase_id = pur and voided_at is null limit 1;
  refused := false;
  begin perform public.record_supplier_payment(pur, 1000, 'cash'); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'an employee recorded a supplier payment'; end if;
  refused := false;
  begin perform public.void_supplier_payment(pay, 'nope'); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'an employee voided a supplier payment'; end if;
  refused := false;
  begin perform public.void_purchase(pur, 'nope'); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'an employee voided a purchase'; end if;
end $$;
reset role;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f1';
do $$
declare
  biz uuid := (select v::uuid from public._fixture where k = 'fin_business');
  outlet uuid := (select v::uuid from public._fixture where k = 'fin_outlet');
  widget uuid := (select v::uuid from public._fixture where k = 'fin_widget');
  sup uuid;
  pur uuid;
  pur2 uuid;
  pay1 uuid;
  pay2 uuid;
  n integer;
  refused boolean := false;
begin
  select id into sup from public.suppliers where business_id = biz and name = 'Acme Traders';
  select id into pur from public.purchases
   where business_id = biz and client_request_id = '40000000-0000-0000-0000-000000000001';
  select id into pay1 from public.supplier_payments
   where purchase_id = pur and amount_paise = 16500 and voided_at is null;

  pay2 := public.record_supplier_payment(
    pur, 10000, 'upi', now(), 'UPI-123', 'part payment',
    '50000000-0000-0000-0000-000000000001'::uuid
  );
  if pay2 is null then raise exception 'owner supplier payment failed'; end if;
  if not exists (
    select 1 from public.purchase_balances
     where purchase_id = pur and paid_paise = 26500 and balance_paise = 20000
       and status = 'partly_paid'
  ) then
    raise exception 'supplier payment did not reduce the balance';
  end if;
  if public.record_supplier_payment(
    pur, 10000, 'upi', now(), 'UPI-123', 'part payment',
    '50000000-0000-0000-0000-000000000001'::uuid
  ) <> pay2 then
    raise exception 'supplier payment replay returned a different id';
  end if;
  select count(*) into n from public.supplier_payments
   where business_id = biz and client_request_id = '50000000-0000-0000-0000-000000000001';
  if n <> 1 then raise exception 'supplier payment replay duplicated a row'; end if;
  refused := false;
  begin perform public.record_supplier_payment(pur, 25000, 'cash'); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'supplier overpayment was accepted'; end if;

  perform public.void_supplier_payment(pay2, 'Wrong entry');
  if not exists (
    select 1 from public.supplier_payments
     where id = pay2 and voided_at is not null and voided_by = auth.uid()
       and void_reason = 'Wrong entry'
  ) then
    raise exception 'supplier payment was not voided';
  end if;
  if not exists (
    select 1 from public.purchase_balances
     where purchase_id = pur and paid_paise = 16500 and balance_paise = 30000
  ) then
    raise exception 'voiding the payment did not restore the balance';
  end if;
  refused := false;
  begin perform public.void_supplier_payment(pay2, 'again'); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'a supplier payment was voided twice'; end if;

  refused := false;
  begin perform public.void_purchase(pur, 'damaged'); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'a purchase with a live payment was voided'; end if;

  perform public.void_supplier_payment(pay1, 'Returned goods');
  perform public.void_purchase(pur, 'Damaged goods');
  if not exists (
    select 1 from public.purchases
     where id = pur and voided_at is not null and voided_by = auth.uid()
       and void_reason = 'Damaged goods'
  ) then
    raise exception 'purchase was not marked void';
  end if;
  if not exists (
    select 1 from public.purchase_balances
     where purchase_id = pur and status = 'void' and balance_paise = 0 and paid_paise = 0
  ) then
    raise exception 'voided purchase balance is wrong';
  end if;
  if (select count(*) from public.stock_movements
       where business_id = biz and kind = 'purchase_void' and note = 'Purchase voided') <> 2 then
    raise exception 'voiding a purchase did not write two purchase_void movements';
  end if;
  if (select coalesce(sum(qty), 0) from public.stock_movements
       where business_id = biz and kind = 'purchase_void') <> -15 then
    raise exception 'purchase_void quantities are wrong';
  end if;
  if not exists (
    select 1 from public.supplier_balances
     where supplier_id = sup and billed_paise = 0 and paid_paise = 0
       and outstanding_paise = 0 and open_bill_count = 0
  ) then
    raise exception 'voiding the sole purchase did not clear supplier balance';
  end if;

  -- Same invoice is accepted again after the earlier purchase was voided.
  pur2 := public.record_purchase(
    p_business => biz, p_supplier => sup,
    p_lines => jsonb_build_array(
      jsonb_build_object('product_id', widget, 'outlet_id', outlet, 'qty', 1, 'unit_cost_paise', 4000)
    ),
    p_invoice_no => 'INV-100',
    p_due_date => date '2020-01-01',
    p_client_request_id => '40000000-0000-0000-0000-000000000004'::uuid
  );
  if not exists (
    select 1 from public.purchase_balances
     where purchase_id = pur2 and status = 'unpaid' and balance_paise = 4000
  ) then
    raise exception 'new purchase after void is wrong';
  end if;
  if not exists (
    select 1 from public.payables_summary(biz)
     where outstanding_paise = 4000 and overdue_paise = 4000
       and open_bill_count = 1 and supplier_count = 1
  ) then
    raise exception 'payables summary is wrong';
  end if;
  if not exists (select 1 from public.audit_events where business_id = biz and action = 'purchase.recorded')
     or not exists (select 1 from public.audit_events where business_id = biz and action = 'purchase.voided')
     or not exists (select 1 from public.audit_events where business_id = biz and action = 'supplier_payment.voided') then
    raise exception 'purchase/payment audit rows missing';
  end if;
  update public.suppliers set address = 'New Road' where id = sup;
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'owner could not update a supplier'; end if;
end $$;
reset role;

-- Purchase quantity rounding and void_purchase stock availability.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f1';
do $$
declare
  biz uuid := (select v::uuid from public._fixture where k = 'fin_business');
  outlet uuid := (select v::uuid from public._fixture where k = 'fin_outlet');
  sup uuid;
  prod uuid;
  pur_round uuid;
  refused boolean := false;
begin
  select id into sup from public.suppliers
   where business_id = biz and name = 'Acme Traders';
  insert into public.products (business_id, sku, name, category, cost_paise, price_paise)
  values (biz, 'FIN-R', 'Finance Round Item', 'Tools', 1000, 2000)
  returning id into prod;

  pur_round := public.record_purchase(
    p_business => biz,
    p_supplier => sup,
    p_lines => jsonb_build_array(
      jsonb_build_object(
        'product_id', prod, 'outlet_id', outlet,
        'qty', 1.2345, 'unit_cost_paise', 1000
      )
    ),
    p_invoice_no => 'ROUND-1',
    p_client_request_id => '40000000-0000-0000-0000-000000000010'::uuid
  );
  if not exists (
    select 1 from public.purchase_items
     where purchase_id = pur_round and qty = 1.235 and line_total_paise = 1235
  ) then
    raise exception 'purchase qty was not rounded before the line total';
  end if;
  if not exists (
    select 1 from public.purchase_balances
     where purchase_id = pur_round and total_paise = 1235
       and balance_paise = 1235 and status = 'unpaid'
  ) then
    raise exception 'rounded purchase total is wrong';
  end if;

  -- Sell some of the received goods: voiding the purchase would now take the
  -- shelf negative, so it must be refused with a clear message.
  perform public.record_sale(
    biz, outlet,
    jsonb_build_array(jsonb_build_object('product_id', prod, 'qty', 1)),
    'cash'
  );
  refused := false;
  begin
    perform public.void_purchase(pur_round, 'test');
  exception when raise_exception then
    if sqlerrm not like '%stock is adjusted%' then
      raise exception 'void stock refusal message was unclear: %', sqlerrm;
    end if;
    refused := true;
  end;
  if not refused then raise exception 'a purchase whose stock was sold was voided'; end if;
  if not exists (select 1 from public.purchases where id = pur_round and voided_at is null) then
    raise exception 'refused void changed the purchase';
  end if;
  if (select coalesce(sum(qty), 0) from public.stock_movements
       where product_id = prod and outlet_id = outlet) <> 0.235 then
    raise exception 'refused void changed stock to %',
      (select coalesce(sum(qty), 0) from public.stock_movements
        where product_id = prod and outlet_id = outlet);
  end if;
end $$;
reset role;

-- Expenses: employee pending, owner approve/reject/void, visibility.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f2';
do $$
declare
  biz uuid := (select v::uuid from public._fixture where k = 'fin_business');
  outlet uuid := (select v::uuid from public._fixture where k = 'fin_outlet');
  other_outlet uuid := (select v::uuid from public._fixture where k = 'other_outlet');
  e1 uuid;
  n integer;
  today_local date;
  refused boolean := false;
begin
  today_local := (now() at time zone 'Asia/Kolkata')::date;
  e1 := public.create_expense(
    p_business => biz, p_amount_paise => 25000, p_category => '  Rent ',
    p_paid_from => 'cash', p_outlet => outlet, p_payee => 'Landlord',
    p_note => 'December rent',
    p_client_request_id => '60000000-0000-0000-0000-000000000001'::uuid
  );
  if e1 is null then raise exception 'employee expense was not created'; end if;
  if not exists (
    select 1 from public.expenses
     where id = e1 and status = 'pending' and payer_user_id = auth.uid()
       and created_by = auth.uid() and category = 'Rent' and incurred_on = today_local
       and decided_by is null and decided_at is null
  ) then
    raise exception 'employee expense fields are wrong';
  end if;
  if public.create_expense(
    p_business => biz, p_amount_paise => 25000, p_category => '  Rent ',
    p_paid_from => 'cash', p_outlet => outlet, p_payee => 'Landlord',
    p_note => 'December rent',
    p_client_request_id => '60000000-0000-0000-0000-000000000001'::uuid
  ) <> e1 then
    raise exception 'expense replay returned a different id';
  end if;
  select count(*) into n from public.expenses
   where business_id = biz and client_request_id = '60000000-0000-0000-0000-000000000001';
  if n <> 1 then raise exception 'expense replay duplicated a row'; end if;

  refused := false;
  begin
    perform public.create_expense(biz, 100, 'Travel', 'cash', null, null, null, today_local + 1, null);
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'a future-dated expense was accepted'; end if;
  refused := false;
  begin
    perform public.create_expense(biz, 100, 'Travel', 'cheque');
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'an invalid paid_from was accepted'; end if;
  refused := false;
  begin
    perform public.create_expense(biz, 0, 'Travel', 'cash');
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'a zero expense was accepted'; end if;
  refused := false;
  begin
    perform public.create_expense(biz, 100, 'Travel', 'cash', other_outlet);
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'an expense at another business outlet was accepted'; end if;
  refused := false;
  begin
    perform public.decide_expense(e1, true, null);
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'an employee decided an expense'; end if;
  refused := false;
  begin
    perform public.void_expense(e1, 'x');
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'an employee voided an expense'; end if;
end $$;
reset role;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f1';
do $$
declare
  biz uuid := (select v::uuid from public._fixture where k = 'fin_business');
  outlet uuid := (select v::uuid from public._fixture where k = 'fin_outlet');
  e1 uuid;
  o1 uuid;
  n integer;
  refused boolean := false;
begin
  select id into e1 from public.expenses
   where business_id = biz and client_request_id = '60000000-0000-0000-0000-000000000001';
  o1 := public.create_expense(
    biz, 50000, 'Electricity', 'bank', outlet, 'Power Co', null, null,
    '60000000-0000-0000-0000-000000000002'::uuid
  );
  if not exists (
    select 1 from public.expenses
     where id = o1 and status = 'approved' and decided_by = auth.uid()
       and decided_at is not null and payer_user_id = auth.uid()
  ) then
    raise exception 'owner expense was not auto-approved';
  end if;
  select count(*) into n from public.expenses where business_id = biz;
  if n <> 2 then raise exception 'owner should see 2 expenses, saw %', n; end if;
  if not exists (select 1 from public.audit_events where business_id = biz and action = 'expense.submitted')
     or not exists (select 1 from public.audit_events where business_id = biz and action = 'expense.created') then
    raise exception 'expense creation was not audited';
  end if;

  perform public.decide_expense(e1, false, 'Not approved');
  if not exists (
    select 1 from public.expenses
     where id = e1 and status = 'rejected' and decided_by = auth.uid()
       and decided_at is not null and decision_note = 'Not approved'
  ) then
    raise exception 'owner rejection was not stored';
  end if;
  refused := false;
  begin perform public.decide_expense(e1, true, null); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'a decided expense was decided again'; end if;
  refused := false;
  begin perform public.void_expense(e1, 'nope'); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'a rejected expense was voided'; end if;

  perform public.void_expense(o1, 'Duplicate entry');
  if not exists (
    select 1 from public.expenses
     where id = o1 and status = 'voided' and voided_by = auth.uid()
       and voided_at is not null and void_reason = 'Duplicate entry'
  ) then
    raise exception 'approved expense was not voided';
  end if;
  refused := false;
  begin perform public.void_expense(o1, 'again'); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'an expense was voided twice'; end if;
  if not exists (select 1 from public.audit_events where business_id = biz and action = 'expense.rejected')
     or not exists (select 1 from public.audit_events where business_id = biz and action = 'expense.voided') then
    raise exception 'expense decision was not audited';
  end if;
end $$;
reset role;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f2';
do $$
declare
  biz uuid := (select v::uuid from public._fixture where k = 'fin_business');
  e2 uuid;
  n integer;
begin
  select count(*) into n from public.expenses where business_id = biz;
  if n <> 1 then raise exception 'employee should see only own expense, saw %', n; end if;
  e2 := public.create_expense(
    biz, 12000, 'Supplies', 'personal', null, 'Stationery', null, null,
    '60000000-0000-0000-0000-000000000003'::uuid
  );
  if not exists (
    select 1 from public.expenses
     where id = e2 and status = 'pending' and paid_from = 'personal'
       and payer_user_id = auth.uid()
  ) then
    raise exception 'second employee expense is wrong';
  end if;
end $$;
reset role;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f1';
do $$
declare
  biz uuid := (select v::uuid from public._fixture where k = 'fin_business');
  e2 uuid;
  n integer;
begin
  select id into e2 from public.expenses
   where business_id = biz and client_request_id = '60000000-0000-0000-0000-000000000003';
  perform public.decide_expense(e2, true, 'Approved');
  if not exists (
    select 1 from public.expenses
     where id = e2 and status = 'approved' and decided_by = auth.uid()
       and decision_note = 'Approved'
  ) then
    raise exception 'employee expense approval failed';
  end if;
  if not exists (select 1 from public.audit_events where business_id = biz and action = 'expense.approved') then
    raise exception 'expense approval was not audited';
  end if;
  select count(*) into n from public.expenses where business_id = biz;
  if n <> 3 then raise exception 'owner should see 3 expenses, saw %', n; end if;
end $$;
reset role;

set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f2';
do $$
declare
  biz uuid := (select v::uuid from public._fixture where k = 'fin_business');
  e2 uuid;
  n integer;
  refused boolean := false;
begin
  select id into e2 from public.expenses
   where business_id = biz and client_request_id = '60000000-0000-0000-0000-000000000003';
  select count(*) into n from public.expenses where business_id = biz;
  if n <> 2 then raise exception 'employee should see 2 own expenses, saw %', n; end if;
  refused := false;
  begin perform public.void_expense(e2, 'x'); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'an employee voided an approved expense'; end if;
end $$;
reset role;

-- Restricted movement kinds and direct-write grant refusals.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f2';
do $$
declare
  biz uuid := (select v::uuid from public._fixture where k = 'fin_business');
  outlet uuid := (select v::uuid from public._fixture where k = 'fin_outlet');
  widget uuid := (select v::uuid from public._fixture where k = 'fin_widget');
  cust uuid := (select v::uuid from public._fixture where k = 'fin_customer');
  n integer;
  refused boolean;
begin
  refused := false;
  begin
    perform public.record_stock(biz, outlet, widget, 'purchase_void'::public.movement_kind, 1);
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'record_stock allowed purchase_void'; end if;
  refused := false;
  begin
    perform public.record_stock(biz, outlet, widget, 'purchase_return'::public.movement_kind, 1);
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'record_stock allowed purchase_return'; end if;
  -- Existing kinds still work.
  perform public.record_stock(biz, outlet, widget, 'adjustment'::public.movement_kind, 1, null, 'count check');

  refused := false;
  begin
    insert into public.stock_movements (business_id, outlet_id, product_id, kind, qty)
    values (biz, outlet, widget, 'purchase_void', -1);
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'direct purchase_void insert was accepted'; end if;
  refused := false;
  begin
    insert into public.stock_movements (business_id, outlet_id, product_id, kind, qty)
    values (biz, outlet, widget, 'purchase_return', -1);
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'direct purchase_return insert was accepted'; end if;

  refused := false;
  begin
    insert into public.bill_counters (business_id, bill_date, last_sequence)
    values (biz, current_date, 1);
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'bill_counters accepted a direct insert'; end if;
  refused := false;
  begin
    insert into public.customers (business_id, name) values (biz, 'Direct Customer');
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'customers accepted a direct insert'; end if;
  refused := false;
  begin
    insert into public.customer_payments
      (business_id, customer_id, outlet_id, amount_paise, method, client_request_id)
    values (biz, cust, outlet, 1, 'cash', gen_random_uuid());
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'customer_payments accepted a direct insert'; end if;
  refused := false;
  begin
    insert into public.customer_ledger (business_id, customer_id, kind, amount_paise)
    values (biz, cust, 'opening', 1);
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'customer_ledger accepted a direct insert'; end if;
  refused := false;
  begin
    insert into public.purchases (business_id, supplier_id, lines_total_paise, total_paise)
    values (biz, gen_random_uuid(), 1, 1);
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'purchases accepted a direct insert'; end if;
  refused := false;
  begin
    insert into public.purchase_items
      (purchase_id, business_id, product_id, outlet_id, qty, unit_cost_paise,
       line_total_paise, stock_movement_id)
    values (gen_random_uuid(), biz, widget, outlet, 1, 1, 1, gen_random_uuid());
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'purchase_items accepted a direct insert'; end if;
  refused := false;
  begin
    insert into public.supplier_payments (business_id, purchase_id, amount_paise)
    values (biz, gen_random_uuid(), 1);
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'supplier_payments accepted a direct insert'; end if;
  refused := false;
  begin
    insert into public.expenses (business_id, category, amount_paise, paid_from, incurred_on)
    values (biz, 'X', 1, 'cash', current_date);
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'expenses accepted a direct insert'; end if;
  refused := false;
  begin
    insert into public.suppliers (business_id, name) values (biz, 'Direct Supplier');
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'suppliers accepted a direct insert'; end if;

  refused := false;
  begin
    update public.expenses set note = 'hacked' where business_id = biz;
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'expenses accepted a direct update'; end if;
  refused := false;
  begin
    update public.customer_payments set note = 'hacked' where business_id = biz;
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'customer_payments accepted a direct update'; end if;
  refused := false;
  begin
    update public.customer_ledger set note = 'hacked' where business_id = biz;
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'customer_ledger accepted a direct update'; end if;
  refused := false;
  begin
    update public.purchases set note = 'hacked' where business_id = biz;
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'purchases accepted a direct update'; end if;
  refused := false;
  begin
    update public.supplier_payments set amount_paise = 1 where business_id = biz;
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'supplier_payments accepted a direct update'; end if;
  refused := false;
  begin
    delete from public.customers where business_id = biz;
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'customers accepted a direct delete'; end if;
  refused := false;
  begin
    delete from public.suppliers where business_id = biz;
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'suppliers accepted a direct delete'; end if;

  -- An employee's supplier update matches no row (owner policy).
  update public.suppliers set active = false
   where business_id = biz and name = 'Acme Traders';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'an employee updated % supplier rows', n; end if;

  -- An employee cannot change the business timezone either.
  update public.businesses set timezone = 'UTC' where id = biz;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'an employee changed the business timezone'; end if;
end $$;
reset role;

-- Cross-tenant isolation for the finance tables, views and RPCs.
set role authenticated;
set "request.jwt.claim.sub" = '00000000-0000-0000-0000-0000000000f3';
do $$
declare
  fin uuid := (select v::uuid from public._fixture where k = 'fin_business');
  fin_customer uuid := (select v::uuid from public._fixture where k = 'fin_customer');
  fin_outlet uuid := (select v::uuid from public._fixture where k = 'fin_outlet');
  fin_widget uuid := (select v::uuid from public._fixture where k = 'fin_widget');
  n integer;
  refused boolean := false;
begin
  select count(*) into n from public.customers where business_id = fin;
  if n <> 0 then raise exception 'other tenant saw % customers', n; end if;
  select count(*) into n from public.customer_payments where business_id = fin;
  if n <> 0 then raise exception 'other tenant saw % customer payments', n; end if;
  select count(*) into n from public.customer_ledger where business_id = fin;
  if n <> 0 then raise exception 'other tenant saw % customer ledger rows', n; end if;
  select count(*) into n from public.expenses where business_id = fin;
  if n <> 0 then raise exception 'other tenant saw % expenses', n; end if;
  select count(*) into n from public.purchases where business_id = fin;
  if n <> 0 then raise exception 'other tenant saw % purchases', n; end if;
  select count(*) into n from public.purchase_items where business_id = fin;
  if n <> 0 then raise exception 'other tenant saw % purchase items', n; end if;
  select count(*) into n from public.supplier_payments where business_id = fin;
  if n <> 0 then raise exception 'other tenant saw % supplier payments', n; end if;
  select count(*) into n from public.suppliers where business_id = fin;
  if n <> 0 then raise exception 'other tenant saw % suppliers', n; end if;
  select count(*) into n from public.sale_balances where business_id = fin;
  if n <> 0 then raise exception 'other tenant saw % sale balances', n; end if;
  select count(*) into n from public.customer_balances where business_id = fin;
  if n <> 0 then raise exception 'other tenant saw % customer balances', n; end if;
  select count(*) into n from public.purchase_balances where business_id = fin;
  if n <> 0 then raise exception 'other tenant saw % purchase balances', n; end if;
  select count(*) into n from public.supplier_balances where business_id = fin;
  if n <> 0 then raise exception 'other tenant saw % supplier balances', n; end if;

  refused := false;
  begin perform public.create_customer(fin, 'Intruder', null); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'cross-tenant create_customer accepted'; end if;
  refused := false;
  begin perform public.create_supplier(fin, 'Intruder', null); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'cross-tenant create_supplier accepted'; end if;
  refused := false;
  begin perform public.create_expense(fin, 100, 'Travel', 'cash'); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'cross-tenant create_expense accepted'; end if;
  refused := false;
  begin perform public.customer_bills(fin_customer); exception when raise_exception then refused := true; end;
  if not refused then raise exception 'cross-tenant customer_bills accepted'; end if;
  refused := false;
  begin
    perform public.record_customer_payment(fin, fin_customer, 100, 'cash', fin_outlet);
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'cross-tenant customer payment accepted'; end if;
  refused := false;
  begin
    perform public.record_sale(
      fin, fin_outlet,
      jsonb_build_array(jsonb_build_object('product_id', fin_widget, 'qty', 1)),
      'cash'
    );
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'cross-tenant sale accepted'; end if;
  refused := false;
  begin
    perform public.record_purchase(
      fin, gen_random_uuid(),
      jsonb_build_array(
        jsonb_build_object('product_id', fin_widget, 'outlet_id', fin_outlet, 'qty', 1, 'unit_cost_paise', 1)
      )
    );
  exception when raise_exception then refused := true;
  end;
  if not refused then raise exception 'cross-tenant purchase accepted'; end if;
  refused := false;
  begin
    insert into public.stock_movements (business_id, outlet_id, product_id, kind, qty)
    values (fin, fin_outlet, fin_widget, 'adjustment', 1);
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'cross-tenant stock movement accepted'; end if;
end $$;
reset role;

drop table public._fixture;

rollback;

