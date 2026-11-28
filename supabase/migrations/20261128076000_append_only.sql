-- Append-only, enforced by grants as well as by policy.
--
-- Supabase's project defaults give `authenticated` every privilege in `public`,
-- so a missing policy answers 204 (zero rows touched) instead of refusing.
-- For the ledger that is the wrong kind of quiet: a caller cannot tell "your
-- correction was recorded" from "nothing happened". Revoking the grants makes
-- the API answer permission denied, which is what the model promises.

revoke update, delete on public.stock_movements from authenticated;
revoke update, delete on public.sales from authenticated;
revoke delete on public.sale_items from authenticated;
