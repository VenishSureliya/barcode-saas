# Builds the Android client. Use -Release once signing is configured.
# Usage: .\scripts\build-android.ps1 -ApiBaseUrl https://api.example.com [-Release] `
#          [-ManifestUrl https://stockly-releases.pages.dev/latest.json]
param(
  [string]$ApiBaseUrl = 'http://10.0.2.2:8080',
  [string]$ManifestUrl = '',
  [switch]$Release
)

$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..\apps\mobile')
try {
  $mode = if ($Release) { '--release' } else { '--debug' }
  $defines = "--dart-define=API_BASE_URL=$ApiBaseUrl"
  # Without this the app has no update address, so it hides the update button.
  if ($ManifestUrl) { $defines += " --dart-define=UPDATE_MANIFEST_URL=$ManifestUrl" }
  flutter build apk $mode $defines
  Write-Host "APK: build\app\outputs\flutter-apk"
} finally {
  Pop-Location
}
