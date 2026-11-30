# Scanning SaaS

One codebase, two targets: **Flutter web** for desktop and **native Flutter** for
Android/iOS. Domain logic, state and widgets are shared; only platform chrome differs.

## Layout

```
pubspec.yaml              pub workspace root - one lockfile for everything
analysis_options.yaml     shared strict lints, included by every package
packages/core/            pure Dart. Models, config, ApiClient, ScanService. No Flutter.
packages/app_shared/      Flutter layer. shadcn_ui theme, providers, shared widgets.
apps/web/                 desktop SaaS  -> Flutter web
apps/mobile/              native app   -> Android / iOS
scripts/                  build helpers
docs/DECISIONS.md         why the stack looks like this (ADR-lite)
docs/RELEASING.md         online setup, update tiers, free hosting
```

Dependency direction is one-way: `apps/* -> app_shared -> app_core`. Nothing points back.

## Status

| Check | Result |
|---|---|
| `flutter analyze` | clean |
| `dart test packages/core` | 13 passing |
| `flutter test packages/app_shared` | 44 passing |
| `flutter test apps/web` / `apps/mobile` | 3 / 1 passing |
| `flutter build web --release` | ✅ https://stockly-demo-drv.pages.dev |
| `shorebird release android` | ✅ 16.4 MB arm64, installed on Redmi Note 9 Pro |
| `shorebird patch android` | ✅ 71 KB patch applied over the air |

The dashboard demo is complete (KPIs, revenue chart, category split, activity tabs,
restock list) in the blue/red brand theme. Sign-in, shop creation and invite codes
are wired to Supabase; the dashboard still reads mock data.

The phone updates itself: Dart changes ship as a Shorebird patch and land on the next
launch, with no cable and no reinstall. Web redeploys on every merge. Sizes and the
release commands are in `docs/RELEASING.md`.

Toolchain: Flutter 3.50.1 · Dart 3.14.0 · Android SDK 36 · JDK 21.

## Commands

```powershell
flutter pub get                     # root only - members share one resolution
flutter analyze
dart test packages/core
flutter test packages/app_shared
flutter test apps/web
flutter test apps/mobile

cd apps/web;    flutter run -d chrome `
  --dart-define=SUPABASE_URL=https://vvudnolnlddzeiybcjbq.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...

# UI work without a backend or credentials: runs the app signed in as the demo
# owner, so the dashboard renders from mock data.
cd apps/web;    flutter run -d chrome -t lib/preview_main.dart

cd apps/mobile; flutter run `
  --dart-define=SUPABASE_URL=https://vvudnolnlddzeiybcjbq.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...

.\scripts\build-android.ps1 -Release `
  -ManifestUrl https://stockly-releases.pages.dev/latest.json
.\scripts\build-web.ps1             # release web build, Supabase defines included
```

There is no root `test/` directory, so `flutter test` at the repository root does
nothing: run the four suites above (CI runs them one by one).

## Conventions

- **One responsibility per file.** Add a folder only when the code exists; no empty
  `data/domain/presentation` skeletons.
- **Interfaces where the seam is real.** `ScanService` is an interface because the input
  device varies. Everything else uses plain classes until a second implementation appears.
- **No singletons.** Dependencies come from Riverpod providers, so tests swap them freely.
- **No direct pushes to `main`.** Every feature, fix or update works on its own branch
  (`feat/...`, `fix/...`, `chore/...`) and lands as a PR. `main` is merged only after the
  owner says so, explicitly. CI must be green before merge.
- **Conventional commits** (`feat:`, `fix:`, `chore:`, `docs:`, `refactor:`, `test:`).
- **Every visual value comes from the theme.** Colours, radii and type sizes live in
  `app_theme.dart`; widgets never hard-code hex values.

## Open setup items

1. **Backend** - auth, shop creation and invites are live on Supabase; the dashboard
   still reads mock data. Schema and RLS are in `supabase/migrations/`.
2. **Online updates** - plan and required accounts in `docs/RELEASING.md`.
3. **Name / package id** - the Android package is still `com.placeholder.app_mobile`
   because changing it makes the next APK a different app: every installed phone
   must uninstall first. The launcher label is already `Stockly`. Checklist in
   `docs/DECISIONS.md` §6.
