#!/usr/bin/env node
// Applies `supabase/migrations/*.sql` to the linked project through the Supabase
// Management API, in filename order, recording each one in the same history
// table the Supabase CLI uses.
//
// Why not `supabase db push`: that needs the database password. This needs only
// an access token, which is already the credential that can change the project
// at all.
//
//   SUPABASE_ACCESS_TOKEN=... SUPABASE_PROJECT_REF=<ref> node scripts/apply-migrations.mjs
//
// Each file is one request, so each is one transaction. That matters for the
// enum migration: Postgres refuses to use an enum value that was added in the
// same transaction, so `transfer_movement_kinds.sql` has to stand alone, and it
// does, because it is a file of its own.

import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

import { runSql } from './lib/management-api.mjs';

const dir = join(process.cwd(), 'supabase', 'migrations');
const files = readdirSync(dir)
  .filter((name) => name.endsWith('.sql'))
  .sort();

// The shape the CLI creates, so `supabase migration list` reads it too.
await runSql(`
  create schema if not exists supabase_migrations;
  create table if not exists supabase_migrations.schema_migrations (
    version text primary key,
    statements text[],
    name text
  );
`);

const applied = new Set(
  (await runSql('select version from supabase_migrations.schema_migrations')).map(
    (row) => row.version,
  ),
);
const pending = files.filter((name) => !applied.has(name.slice(0, 14)));

if (pending.length === 0) {
  console.log('Nothing to apply; the project records every local migration.');
  process.exit(0);
}

for (const name of pending) {
  const version = name.slice(0, 14);
  const body = readFileSync(join(dir, name), 'utf8');
  process.stdout.write(`applying ${name} ... `);
  try {
    await runSql(`begin;\n${body}\ncommit;`);
  } catch (error) {
    console.log('FAILED');
    console.error(error.message);
    process.exit(1);
  }
  await runSql(
    `insert into supabase_migrations.schema_migrations (version, name, statements)
     values ('${version}', '${name.slice(15, -4)}', '{}'::text[])
     on conflict (version) do nothing`,
  );
  console.log('ok');
}
