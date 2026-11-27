# Scanning SaaS

One codebase, two targets: a **Flutter web** app for desktop and a **native Flutter** app
for Android/iOS, sharing all domain logic through `packages/core`.

## Status (verified)

| Check | Result |
|---|---|
| `flutter analyze` | clean |
| `dart test packages/core` | 7/7 pass |
| `flutter test` (web + mobile) | pass |
| `flutter build web --release` | ✅ |
| `flutter build apk --debug` | ✅ |

Toolchain: Flutter 3.50.1 / Dart 3.14.0 · Android SDK 36 · JDK 21 · Gradle cache on `D:`.

## Layout

```
pubspec.yaml            # pub workspace root: one lockfile for everything
analysis_options.yaml   # shared lint + analyzer config (all packages include it)
packages/core/          # pure Dart: models, config, ApiClient, ScanService
apps/web/               # desktop SaaS -> Flutter web
apps/mobile/            # native mobile -> Android / iOS
```

`packages/core` has **no Flutter dependency**. That keeps domain logic testable in
plain Dart and reusable later by a Dart backend or CLI.

## Commands

```powershell
flutter pub get                 # once, from the repo root
flutter analyze                 # whole workspace
dart test packages/core

cd apps/web;    flutter run -d chrome
cd apps/mobile; flutter run                    # with a phone attached via USB

flutter build web --release --dart-define=API_BASE_URL=https://api.example.com
flutter build apk --debug
```

Run `flutter pub get` from the **root** only — members share one resolved dependency set.

## Architecture decisions

### 1. Scanning input is one abstraction, two sources

A USB/Bluetooth scan gun is a *keyboard wedge*: it types the code and presses Enter.
The camera path decodes frames. Both feed `ScanService` and emit the same `ScanEvent`
with a `source` tag, so no screen ever branches on the input device.

- `ScanServiceController` — normalises CR/LF, drops duplicate triggers within 350 ms, broadcasts.
- `KeyboardWedgeParser` — pure-Dart keystroke decoder for global gun capture without a focused field.
- Camera: wire `mobile_scanner` to `reportCameraScan` when that feature lands.

### 2. Updates are three tiers, not one

| Tier | Changes | Mechanism | UX |
|---|---|---|---|
| 0 | Logic, limits, roles, copy | Server + remote config | instant, invisible |
| 1 | Any Dart/UI change (~95%) | Shorebird `patch` | silent, next launch |
| 2 | New plugin / permission / SDK | self-hosted APK + in-app updater | "Update available" |
| 3 | Store review | not needed for this customer | — |

Tier 1 requires `shorebird` and a first release built with it. Tier 2 needs the same
keystore for every APK. Tier 3 is the only path on iOS — see below.

### 3. Desktop is web, mobile is native

Building native UI for the phone would rule out Tier 1/2. Web for desktop gives instant
deploys with no install step at all; native mobile is required for a fast camera scanner.

## Known constraints

- **iOS**: no self-update and no sideloading. Needs a Mac/cloud-Mac, an Apple Developer
  account, and TestFlight or Business Manager distribution. Android has no such limit.
- **Windows native desktop** is not configured (VS C++ Build Tools incomplete). Not needed
  while desktop ships as web.
- **Android emulator** unavailable until hardware virtualization is enabled in BIOS; use a
  USB device.

## Renaming the placeholders

The scaffold uses `app_core` / `app_web` / `app_mobile` and `com.placeholder.app*`.
When the name is final:

1. `name:` in each `pubspec.yaml` + the `app_core:` dependency entries, and the
   `workspace:` paths if directories move.
2. `applicationId` in `apps/mobile/android/app/build.gradle.kts`;
   `PRODUCT_BUNDLE_IDENTIFIER` in `apps/mobile/ios/Runner.xcodeproj`;
   `--org` for a fresh `flutter create` is the cleaner path if nothing custom exists yet.
3. Web: `<title>` and the `name`/`short_name` in `apps/web/web/manifest.json`.

## Next steps

1. Pick the backend (Supabase for speed, or Serverpod/Dart Frog to stay in one language)
   and replace the `ApiClient` stub with real auth.
2. Model the tenant: organisation → users → roles → device registration → scan audit log.
3. Add `mobile_scanner` to `apps/mobile` and wire `reportCameraScan`.
4. Set up Shorebird, then Android release signing (`key.properties`), then the Tier-2
   update endpoint.
5. CI: analyze + test + `build web` on every push; Android release on tag.
