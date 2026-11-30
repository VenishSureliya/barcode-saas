# Builds the Android client. Use -Release once signing is configured.
# Usage: .\scripts\build-android.ps1 -ApiBaseUrl https://api.example.com [-Release] `
#          [-ManifestUrl https://stockly-releases.pages.dev/latest.json]
#
# The Supabase values are public by design (they ship inside the APK), so they
# live here rather than in an untracked file. Without them the app opens on
# "Backend not configured".
param(
  [string]$ApiBaseUrl = 'http://10.0.2.2:8080',
  [string]$SupabaseUrl = 'https://vvudnolnlddzeiybcjbq.supabase.co',
  [string]$SupabasePublishableKey = 'sb_publishable_StpMnZAHCmowtoOfW8gZLA_P_PEUf6p',
  [string]$ManifestUrl = '',
  [switch]$Release
)

$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..\apps\mobile')
try {
  # One element per argument: a single string with spaces is passed to the
  # native command as one argument and Flutter ignores the rest.
  $defines = @(
    "--dart-define=API_BASE_URL=$ApiBaseUrl"
    "--dart-define=SUPABASE_URL=$SupabaseUrl"
    "--dart-define=SUPABASE_PUBLISHABLE_KEY=$SupabasePublishableKey"
  )
  # Without this the app has no update address, so it hides the update button.
  if ($ManifestUrl) { $defines += "--dart-define=UPDATE_MANIFEST_URL=$ManifestUrl" }

  if ($Release) {
    # Same flags as .github/workflows/release-android.yml and docs/RELEASING.md:
    # one ABI, obfuscated, symbols kept so stack traces stay readable.
    flutter build apk --release --target-platform android-arm64 `
      --obfuscate --split-debug-info=build/symbols @defines
    Write-Host "Symbols: build\symbols (keep them with this release)"
    # Only a Shorebird release can receive a Dart patch. This build is a plain
    # Flutter APK, so install it for testing, not as a customer baseline.
    Write-Warning "Local APK: not patchable. Ship releases from the release workflow."
  } else {
    flutter build apk --debug @defines
  }
  Write-Host "APK: build\app\outputs\flutter-apk"
} finally {
  Pop-Location
}
