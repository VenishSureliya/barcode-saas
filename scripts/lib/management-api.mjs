// The Supabase Management API's one SQL endpoint. Not part of the app: it is
// what the migration job and the policy check talk to.
//
// It runs as the project owner, so it bypasses RLS. That is why nothing in the
// app can reach it: the token lives in GitHub secrets, never in a build.
//
//   SUPABASE_ACCESS_TOKEN=... SUPABASE_PROJECT_REF=<ref>

const token = process.env.SUPABASE_ACCESS_TOKEN;
const ref = process.env.SUPABASE_PROJECT_REF;

export function requireCredentials() {
  if (!token || !ref) {
    console.error('Set SUPABASE_ACCESS_TOKEN and SUPABASE_PROJECT_REF.');
    process.exit(1);
  }
}

/// Runs `query` and returns the rows it produced. Throws the server's own
/// message on failure, because that message names the policy or the line.
export async function runSql(query) {
  requireCredentials();
  const response = await fetch(
    `https://api.supabase.com/v1/projects/${ref}/database/query`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ query }),
    },
  );

  const text = await response.text();
  if (!response.ok) {
    let detail = text;
    try {
      detail = JSON.parse(text).message ?? text;
    } catch {
      // Not JSON; the raw body is the detail.
    }
    throw new Error(detail);
  }
  return text ? JSON.parse(text) : [];
}
