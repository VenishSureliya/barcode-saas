-- New ledger kinds used by purchase voids and purchase returns.
--
-- This lives in its own migration on purpose: Postgres refuses to use an enum
-- value that was added in the same transaction, and the purchase functions in
-- later files refer to them.

alter type public.movement_kind add value if not exists 'purchase_void';
alter type public.movement_kind add value if not exists 'purchase_return';
