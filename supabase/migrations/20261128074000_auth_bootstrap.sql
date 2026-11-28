-- Invites, and the first-run bootstrap.
--
-- A chicken and egg: RLS needs a profile to decide anything, and a profile needs
-- an org. Two SECURITY DEFINER functions break the knot without a service key:
--
--   create_org    the caller has no profile: create the shop and make them owner
--   claim_invite  the caller has no profile: redeem a code from an existing shop
--
-- Both refuse once the caller already has a profile, so neither can be replayed
-- to jump between orgs.

create table public.invites (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.orgs (id) on delete cascade,
  -- Optional: pin the invite to one mailbox. Null means any holder of the code.
  email text,
  role public.member_role not null default 'staff',
  -- Short enough to read over the phone, random enough not to guess.
  code text not null unique
    default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)),
  created_by uuid references public.profiles (id) default auth.uid(),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '14 days',
  used_by uuid references auth.users (id),
  used_at timestamptz
);

create index invites_org_idx on public.invites (org_id, created_at desc);

alter table public.invites enable row level security;

create policy invites_read on public.invites
  for select to authenticated
  using (
    org_id = public.current_org_id()
    and public.my_role() in ('owner', 'manager')
  );

create policy invites_insert on public.invites
  for insert to authenticated
  with check (
    org_id = public.current_org_id()
    and public.my_role() in ('owner', 'manager')
    and created_by = auth.uid()
  );

grant select, insert on public.invites to authenticated;

create function public.create_org(org_name text, owner_name text)
returns public.profiles
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  new_org_id uuid;
  member public.profiles;
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;
  if exists (select 1 from public.profiles where id = auth.uid()) then
    raise exception 'This account already belongs to a shop.';
  end if;
  if length(btrim(coalesce(org_name, ''))) = 0 then
    raise exception 'Give the shop a name.';
  end if;
  if length(btrim(coalesce(owner_name, ''))) = 0 then
    raise exception 'Give your name.';
  end if;

  insert into public.orgs (name) values (btrim(org_name))
    returning id into new_org_id;

  insert into public.profiles (id, org_id, full_name, role)
    values (auth.uid(), new_org_id, btrim(owner_name), 'owner')
    returning * into member;

  return member;
end;
$$;

create function public.claim_invite(invite_code text, member_name text)
returns public.profiles
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  invite public.invites;
  member public.profiles;
  caller_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;
  if exists (select 1 from public.profiles where id = auth.uid()) then
    raise exception 'This account already belongs to a shop.';
  end if;
  if length(btrim(coalesce(member_name, ''))) = 0 then
    raise exception 'Give your name.';
  end if;

  select * into invite
    from public.invites
   where code = upper(btrim(coalesce(invite_code, '')))
     for update;

  if not found then
    raise exception 'That invite code is not valid.';
  end if;
  if invite.used_at is not null then
    raise exception 'That invite has already been used.';
  end if;
  if invite.expires_at < now() then
    raise exception 'That invite has expired.';
  end if;
  if invite.email is not null and lower(invite.email) <> caller_email then
    raise exception 'That invite is for a different email address.';
  end if;

  insert into public.profiles (id, org_id, full_name, role)
    values (auth.uid(), invite.org_id, btrim(member_name), invite.role)
    returning * into member;

  update public.invites
     set used_by = auth.uid(), used_at = now()
   where id = invite.id;

  return member;
end;
$$;

revoke execute on function public.create_org(text, text) from public, anon;
revoke execute on function public.claim_invite(text, text) from public, anon;
grant execute on function public.create_org(text, text) to authenticated;
grant execute on function public.claim_invite(text, text) to authenticated;
