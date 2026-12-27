-- Business timezone and per-business, per-local-day bill numbers.
--
-- A bill number is DDMMYY + a 3-digit daily sequence (4+ digits once a day
-- passes 999; it never truncates). The sequence is keyed by the business's
-- local calendar day, derived from sold_at in businesses.timezone. Cancelled
-- sales keep their number: the bill stays in history and the number is not
-- reused. The identity columns are guarded by a trigger so no later update,
-- including a cancellation, can rewrite them.

alter table public.businesses
  add column timezone text not null default 'Asia/Kolkata';

alter table public.businesses
  add constraint businesses_timezone_not_blank check (length(btrim(timezone)) > 0);

-- The owner may change the shop's timezone alongside its name and currency.
grant update (timezone) on public.businesses to authenticated;

-- Internal counter table. RLS is on with no policies and no table privileges:
-- only the SECURITY DEFINER trigger/function touches it.
create table public.bill_counters (
  business_id uuid not null references public.businesses (id) on delete cascade,
  bill_date date not null,
  last_sequence integer not null check (last_sequence > 0),
  primary key (business_id, bill_date)
);

alter table public.bill_counters enable row level security;
revoke all on public.bill_counters from public, anon, authenticated;

alter table public.sales
  add column bill_no text,
  add column bill_date date,
  add column bill_sequence integer;

-- Backfill every existing sale deterministically, including cancelled ones,
-- ordered by (sold_at, id) within each business-local day.
with numbered as (
  select s.id,
         (s.sold_at at time zone b.timezone)::date as local_date,
         row_number() over (
           partition by s.business_id, (s.sold_at at time zone b.timezone)::date
           order by s.sold_at, s.id
         ) as seq
    from public.sales s
    join public.businesses b on b.id = s.business_id
)
update public.sales s
   set bill_date = n.local_date,
       bill_sequence = n.seq::integer,
       bill_no = to_char(n.local_date, 'DDMMYY') ||
                 case
                   when n.seq < 1000 then lpad(n.seq::text, 3, '0')
                   else n.seq::text
                 end
  from numbered n
 where s.id = n.id;

insert into public.bill_counters as bc (business_id, bill_date, last_sequence)
select s.business_id, s.bill_date, max(s.bill_sequence)
  from public.sales s
 group by s.business_id, s.bill_date
on conflict (business_id, bill_date) do update
  set last_sequence = greatest(bc.last_sequence, excluded.last_sequence);

alter table public.sales
  alter column bill_no set not null,
  alter column bill_date set not null,
  alter column bill_sequence set not null;

alter table public.sales
  add constraint sales_bill_sequence_positive check (bill_sequence > 0);

create unique index sales_business_bill_no_idx
  on public.sales (business_id, bill_no);
create unique index sales_business_bill_date_sequence_idx
  on public.sales (business_id, bill_date, bill_sequence);

-- Assigns the number on every insert. The counter upsert takes a row lock on
-- the (business, day) row, so two simultaneous sales get distinct sequences.
create function public.assign_sale_bill_number()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_timezone text;
  v_sold_at timestamptz := coalesce(new.sold_at, now());
  v_bill_date date;
  v_sequence integer;
begin
  select coalesce(b.timezone, 'Asia/Kolkata')
    into v_timezone
    from public.businesses b
   where b.id = new.business_id;
  if v_timezone is null then
    v_timezone := 'Asia/Kolkata';
  end if;

  v_bill_date := (v_sold_at at time zone v_timezone)::date;

  insert into public.bill_counters as bc (business_id, bill_date, last_sequence)
  values (new.business_id, v_bill_date, 1)
  on conflict (business_id, bill_date) do update
    set last_sequence = bc.last_sequence + 1
  returning bc.last_sequence into v_sequence;

  new.sold_at := v_sold_at;
  new.bill_date := v_bill_date;
  new.bill_sequence := v_sequence;
  new.bill_no := to_char(v_bill_date, 'DDMMYY') ||
                 case
                   when v_sequence < 1000 then lpad(v_sequence::text, 3, '0')
                   else v_sequence::text
                 end;
  return new;
end;
$$;

create trigger sales_assign_bill_number
  before insert on public.sales
  for each row execute function public.assign_sale_bill_number();

-- The three bill identity columns are immutable once written. Cancellation
-- updates cancelled_at/cancelled_by and passes through unchanged.
create function public.guard_sale_bill_immutable()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.bill_no is distinct from old.bill_no
     or new.bill_date is distinct from old.bill_date
     or new.bill_sequence is distinct from old.bill_sequence then
    raise exception 'A sale''s bill number cannot be changed.';
  end if;
  return new;
end;
$$;

create trigger sales_guard_bill_immutable
  before update on public.sales
  for each row execute function public.guard_sale_bill_immutable();

revoke execute on function public.assign_sale_bill_number() from public, anon;
revoke execute on function public.guard_sale_bill_immutable() from public, anon;
