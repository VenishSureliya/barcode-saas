# Builds the desktop (web) client with the API endpoint baked in.
# Usage: .\scripts\build-web.ps1 -ApiBaseUrl https://api.example.com
#
# The Supabase values are public by design (they ship inside the bundle), so
# they live here rather than in an untracked file. Row Level Security is what
# protects the data.
param(
  [string]$ApiBaseUrl = 'http://localhost:8080',
  [string]$SupabaseUrl = 'https://vvudnolnlddzeiybcjbq.supabase.co',
  [string]$SupabasePublishableKey = 'sb_publishable_StpMnZAHCmowtoOfW8gZLA_P_PEUf6p'
)

$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..\apps\web')
try {
  # Content hashing keeps repeat visits to a few hundred KB: only files whose
  # bytes changed are downloaded again after a deploy.
  # CanvasKit ships inside the build instead of being fetched from Google's
  # CDN, so the page's Content Security Policy can stay `script-src 'self'`.
  flutter build web --release --web-content-hash --no-web-resources-cdn `
    --dart-define=API_BASE_URL=$ApiBaseUrl `
    --dart-define=SUPABASE_URL=$SupabaseUrl `
    --dart-define=SUPABASE_PUBLISHABLE_KEY=$SupabasePublishableKey
} finally {
  Pop-Location
}
