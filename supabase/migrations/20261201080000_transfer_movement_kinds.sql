-- Two ledger kinds for an inter-outlet transfer.
--
-- This lives in its own migration on purpose: Postgres refuses to use a value
-- that was added to an enum in the same transaction, and the function that
-- writes transfers lives in the next file.

alter type public.movement_kind add value if not exists 'transfer_out';
alter type public.movement_kind add value if not exists 'transfer_in';
