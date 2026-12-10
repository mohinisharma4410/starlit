# Builds a signed release APK and sends it to beta testers with Firebase App Distribution.
#   .\tools\release\beta.ps1 -Notes "Faster feed, fixes for the map"
# One-time: firebase login; create a tester group "beta" in Firebase console → App Distribution;
# set FIREBASE_ANDROID_APP_ID (Firebase console → Project settings → Your apps, "1:...:android:...").
param(
  [Parameter(Mandatory = $true)][string]$Notes,
  [string]$Group = "beta"
)
$ErrorActionPreference = "Stop"
if (-not $env:FIREBASE_ANDROID_APP_ID) { throw "Set FIREBASE_ANDROID_APP_ID first (see docs/RELEASE.md)" }

$version = (Select-String -Path pubspec.yaml -Pattern '^version:\s*(.+)$').Matches[0].Groups[1].Value
Write-Host "Building Starlit $version ..."
flutter test
flutter build apk --release --obfuscate --split-debug-info=build/symbols

firebase appdistribution:distribute build/app/outputs/flutter-apk/app-release.apk `
  --app $env:FIREBASE_ANDROID_APP_ID `
  --groups $Group `
  --release-notes "Starlit $version`n$Notes"
Write-Host "Sent $version to '$Group'. Keep build/symbols to read crash stacks (flutter symbolize)."
