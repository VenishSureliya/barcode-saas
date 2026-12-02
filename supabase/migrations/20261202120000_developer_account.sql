-- ---------------------------------------------------------------------------
-- The developer account.
--
-- The console used to be reachable only through the owner's own login. It is
-- now a separate account, `dev@stocklyshop.in`, that the owner links to the same
-- device and switches to. This makes that account the platform administrator
-- and takes the grant away from the owner's everyday login.
--
-- The Auth user itself (email, password) is created before this runs. If it is
-- missing both statements are no-ops, and the console stays with whoever
-- already has it - a migration must never lock the owner out.
-- ---------------------------------------------------------------------------

insert into public.profiles (id, full_name)
select u.id, 'GStock Developer'
from auth.users u
where lower(u.email) = 'dev@stocklyshop.in'
on conflict (id) do update
  set full_name = excluded.full_name
  where public.profiles.full_name <> excluded.full_name;

insert into public.platform_admins (user_id)
select u.id
from auth.users u
where lower(u.email) = 'dev@stocklyshop.in'
on conflict (user_id) do nothing;

-- Only once the developer row exists is it safe to remove the old grant.
delete from public.platform_admins a
where a.user_id in (
    select u.id
    from auth.users u
    where lower(u.email) = 'venishsureliya@gmail.com'
  )
  and exists (
    select 1
    from public.platform_admins d
    join auth.users u on u.id = d.user_id
    where lower(u.email) = 'dev@stocklyshop.in'
  );
