# Builds the desktop (web) client with the API endpoint baked in.
# Usage: .\scripts\build-web.ps1 -ApiBaseUrl https://api.example.com
param(
  [string]$ApiBaseUrl = 'http://localhost:8080'
)

$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..\apps\web')
try {
  # Content hashing keeps repeat visits to a few hundred KB: only files whose
  # bytes changed are downloaded again after a deploy.
  flutter build web --release --web-content-hash --dart-define=API_BASE_URL=$ApiBaseUrl
} finally {
  Pop-Location
}
