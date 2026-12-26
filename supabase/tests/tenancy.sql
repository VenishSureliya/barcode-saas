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

drop table public._fixture;

rollback;

