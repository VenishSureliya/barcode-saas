# Builds the Android client. Use -Release once signing is configured.
# Usage: .\scripts\build-android.ps1 -ApiBaseUrl https://api.example.com [-Release]
param(
  [string]$ApiBaseUrl = 'http://10.0.2.2:8080',
  [switch]$Release
)

$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..\apps\mobile')
try {
  $mode = if ($Release) { '--release' } else { '--debug' }
  flutter build apk $mode --dart-define=API_BASE_URL=$ApiBaseUrl
  Write-Host "APK: build\app\outputs\flutter-apk"
} finally {
  Pop-Location
}
