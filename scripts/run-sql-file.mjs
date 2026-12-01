#!/usr/bin/env node
// Runs one SQL file against the linked project and reports the first failure.
//
//   SUPABASE_ACCESS_TOKEN=... SUPABASE_PROJECT_REF=<ref> node scripts/run-sql-file.mjs supabase/tests/tenancy.sql
//
// `supabase/tests/tenancy.sql` is written to be run this way: it creates its own
// fixtures and ends in `rollback`, so running it against the live project proves
// the policies without changing a row.

import { readFileSync } from 'node:fs';

import { runSql } from './lib/management-api.mjs';

const path = process.argv[2];
if (!path) {
  console.error('Usage: node scripts/run-sql-file.mjs <file.sql>');
  process.exit(1);
}

try {
  await runSql(readFileSync(path, 'utf8'));
  console.log(`${path} passed`);
} catch (error) {
  console.error(`${path} failed`);
  console.error(error.message);
  process.exit(1);
}
