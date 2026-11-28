-- Defence in depth for the anonymous role.
--
-- Supabase's project defaults grant `anon` full table privileges in `public`, so
-- Row Level Security is the single gate. A policy written as `using (true)` by
-- mistake would then expose a table to anyone holding the publishable key.
-- Revoking the grants means a missing or sloppy policy fails closed.
--
-- The verification run showed the gap: anon PATCH/DELETE on `heartbeat` answered
-- 204 (zero rows touched, RLS did hold) instead of refusing the request outright.

revoke all on all tables in schema public from anon;
revoke all on all sequences in schema public from anon;

-- The keep-alive ping is the one thing anon may read, and only that.
grant select on public.heartbeat to anon;

-- New tables should not inherit the permissive default either.
alter default privileges in schema public revoke all on tables from anon;
alter default privileges in schema public revoke all on sequences from anon;
alter default privileges in schema public revoke execute on functions from public, anon;
