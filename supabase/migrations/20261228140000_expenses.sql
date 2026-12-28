-- Expenses: a small approval workflow separate from stock and sales.
--
-- The table is read directly under RLS (owner sees every expense in the
-- business, an employee sees only the ones they submitted) and written only
-- through the RPCs below. An owner's expense is approved immediately; an
-- employee's starts pending and an owner decides it. Approved expenses can be
-- voided; rejected or pending ones cannot.

-- An earlier failed deploy left an unused public.expenses relation/type behind.
-- It holds no rows from the app (the feature was never live), so clear it before
-- creating the real table; if real rows ever exist this raises instead of
-- dropping data.
do $$
declare
  v_kind text;
  v_rows bigint := 0;
begin
  select c.relkind::text into v_kind
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relname = 'expenses';
  if v_kind is not null then
    if v_kind in ('r', 'p') then
      execute 'select count(*) from public.expenses' into v_rows;
      if v_rows > 0 then
        raise exception 'public.expenses already exists with % rows; resolve it before applying the expenses migration.', v_rows;
      end if;
      execute 'drop table public.expenses cascade';
    elsif v_kind = 'v' then
      execute 'drop view public.expenses cascade';
    elsif v_kind = 'm' then
      execute 'drop materialized view public.expenses cascade';
    else
      execute 'drop table if exists public.expenses cascade';
    end if;
  end if;
  execute 'drop type if exists public.expenses cascade';
end $$;

create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  outlet_id uuid references public.outlets (id),
  category text not null check (length(btrim(category)) > 0),
  payee text,
  note text,
  amount_paise bigint not null check (amount_paise > 0),
  paid_from text not null check (paid_from in ('cash', 'upi', 'card', 'bank', 'personal')),
  payer_user_id uuid references public.profiles (id),
  incurred_on date not null,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected', 'voided')),
  client_request_id uuid,
  created_by uuid references public.profiles (id) default auth.uid(),
  created_at timestamptz not null default now(),
  decided_by uuid references public.profiles (id),
  decided_at timestamptz,
  decision_note text,
  voided_by uuid references public.profiles (id),
  voided_at timestamptz,
  void_reason text,
  constraint expenses_decision_pair_check check ((decided_by is null) = (decided_at is null)),
  constraint expenses_void_pair_check check ((voided_by is null) = (voided_at is null))
);

create unique index expenses_business_client_request_idx
  on public.expenses (business_id, client_request_id)
  where client_request_id is not null;
create index expenses_business_date_idx
  on public.expenses (business_id, incurred_on desc);
create index expenses_business_status_idx
  on public.expenses (business_id, status);
create index expenses_business_creator_idx
  on public.expenses (business_id, created_by);

alter table public.expenses enable row level security;

create policy expenses_read on public.expenses
  for select to authenticated
  using (
    business_id in (select public.my_business_ids())
    and (created_by = auth.uid() or public.is_owner(business_id))
  );

revoke all on public.expenses from public, anon, authenticated;
grant select on public.expenses to authenticated;

create or replace function public.create_expense(
  p_business uuid,
  p_amount_paise bigint,
  p_category text,
  p_paid_from text,
  p_outlet uuid default null,
  p_payee text default null,
  p_note text default null,
  p_incurred_on date default null,
  p_client_request_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_existing uuid;
  v_category text;
  v_paid_from text;
  v_payee text;
  v_note text;
  v_timezone text;
  v_today date;
  v_incurred_on date;
  v_owner boolean;
  v_status text;
  v_expense_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;
  if not public.is_member(p_business) then
    raise exception 'You do not belong to this business.';
  end if;

  if p_client_request_id is not null then
    select e.id into v_existing
      from public.expenses e
     where e.business_id = p_business
       and e.client_request_id = p_client_request_id;
    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  if p_amount_paise is null or p_amount_paise <= 0 then
    raise exception 'Enter an expense amount above zero.';
  end if;
  v_category := btrim(coalesce(p_category, ''));
  if length(v_category) = 0 then
    raise exception 'Give the expense a category.';
  end if;
  v_paid_from := lower(btrim(coalesce(p_paid_from, '')));
  if v_paid_from not in ('cash', 'upi', 'card', 'bank', 'personal') then
    raise exception 'Choose cash, UPI, card, bank or personal.';
  end if;
  if p_outlet is not null and not exists (
    select 1 from public.outlets o
     where o.id = p_outlet and o.business_id = p_business
  ) then
    raise exception 'That outlet is not in this business.';
  end if;
  v_payee := nullif(btrim(coalesce(p_payee, '')), '');
  v_note := nullif(btrim(coalesce(p_note, '')), '');

  select coalesce(b.timezone, 'Asia/Kolkata')
    into v_timezone
    from public.businesses b
   where b.id = p_business;
  if v_timezone is null then
    v_timezone := 'Asia/Kolkata';
  end if;
  v_today := (now() at time zone v_timezone)::date;
  v_incurred_on := coalesce(p_incurred_on, v_today);
  if v_incurred_on > v_today then
    raise exception 'An expense cannot be dated in the future.';
  end if;

  v_owner := public.is_owner(p_business);
  v_status := case when v_owner then 'approved' else 'pending' end;

  insert into public.expenses (
    business_id, outlet_id, category, payee, note, amount_paise, paid_from,
    payer_user_id, incurred_on, status, client_request_id, created_by,
    decided_by, decided_at
  ) values (
    p_business, p_outlet, v_category, v_payee, v_note, p_amount_paise, v_paid_from,
    auth.uid(), v_incurred_on, v_status, p_client_request_id, auth.uid(),
    case when v_owner then auth.uid() else null end,
    case when v_owner then now() else null end
  )
  returning id into v_expense_id;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    p_business,
    auth.uid(),
    case when v_owner then 'expense.created' else 'expense.submitted' end,
    v_expense_id::text,
    jsonb_build_object(
      'expense_id', v_expense_id,
      'amount_paise', p_amount_paise,
      'category', v_category,
      'paid_from', v_paid_from,
      'status', v_status,
      'incurred_on', v_incurred_on,
      'outlet_id', p_outlet
    )
  );
  return v_expense_id;
end;
$$;

create or replace function public.decide_expense(
  p_expense uuid,
  p_approve boolean,
  p_note text default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_expense public.expenses;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_status text;
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;
  if p_approve is null then
    raise exception 'Say whether to approve or reject this expense.';
  end if;

  select * into v_expense
    from public.expenses e
   where e.id = p_expense
     for update;
  if not found then
    raise exception 'That expense was not found.';
  end if;
  if not public.is_owner(v_expense.business_id) then
    raise exception 'Only an owner can decide an expense.';
  end if;
  if v_expense.status <> 'pending' then
    raise exception 'That expense has already been decided.';
  end if;

  v_status := case when p_approve then 'approved' else 'rejected' end;

  update public.expenses
     set status = v_status,
         decided_by = auth.uid(),
         decided_at = now(),
         decision_note = v_note
   where id = p_expense;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    v_expense.business_id,
    auth.uid(),
    case when p_approve then 'expense.approved' else 'expense.rejected' end,
    p_expense::text,
    jsonb_build_object(
      'expense_id', p_expense,
      'amount_paise', v_expense.amount_paise,
      'status', v_status,
      'note', v_note
    )
  );
end;
$$;

create or replace function public.void_expense(
  p_expense uuid,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_expense public.expenses;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;

  select * into v_expense
    from public.expenses e
   where e.id = p_expense
     for update;
  if not found then
    raise exception 'That expense was not found.';
  end if;
  if not public.is_owner(v_expense.business_id) then
    raise exception 'Only an owner can void an expense.';
  end if;
  if v_expense.status <> 'approved' then
    raise exception 'Only an approved expense can be voided.';
  end if;

  update public.expenses
     set status = 'voided',
         voided_by = auth.uid(),
         voided_at = now(),
         void_reason = v_reason
   where id = p_expense;

  insert into public.audit_events (business_id, actor_id, action, subject, detail)
  values (
    v_expense.business_id,
    auth.uid(),
    'expense.voided',
    p_expense::text,
    jsonb_build_object(
      'expense_id', p_expense,
      'amount_paise', v_expense.amount_paise,
      'reason', v_reason
    )
  );
end;
$$;

revoke execute on function public.create_expense(uuid, bigint, text, text, uuid, text, text, date, uuid) from public, anon;
grant execute on function public.create_expense(uuid, bigint, text, text, uuid, text, text, date, uuid) to authenticated;

revoke execute on function public.decide_expense(uuid, boolean, text) from public, anon;
grant execute on function public.decide_expense(uuid, boolean, text) to authenticated;

revoke execute on function public.void_expense(uuid, text) from public, anon;
grant execute on function public.void_expense(uuid, text) to authenticated;
