# Scanning SaaS

One codebase, two targets: **Flutter web** for desktop and **native Flutter** for
Android/iOS. Domain logic, state and widgets are shared; only platform chrome differs.

## Layout

```
pubspec.yaml              pub workspace root - one lockfile for everything
analysis_options.yaml     shared strict lints, included by every package
packages/core/            pure Dart. Models, config, ApiClient, ScanService. No Flutter.
packages/app_shared/      Flutter layer. Astryx theme tokens, providers, shared widgets.
apps/web/                 desktop SaaS  -> Flutter web
apps/mobile/              native app   -> Android / iOS
scripts/                  build helpers
docs/DECISIONS.md         why the stack looks like this (ADR-lite)
```

Dependency direction is one-way: `apps/* -> app_shared -> app_core`. Nothing points back.

## Status

| Check | Result |
|---|---|
| `flutter analyze` | clean |
| `dart test packages/core` | 7 passing |
| `flutter test packages/app_shared` | 3 passing |
| `flutter test apps/web` / `apps/mobile` | 2 / 1 passing |
| `flutter build web --release` | ✅ |
| `flutter build apk --debug` | ✅ |

Toolchain: Flutter 3.50.1 · Dart 3.14.0 · Android SDK 36 · JDK 21.

## Commands

```powershell
flutter pub get                     # root only - members share one resolution
flutter analyze
dart test packages/core
flutter test packages/app_shared

cd apps/web;    flutter run -d chrome
cd apps/mobile; flutter run          # phone attached over USB

flutter build web --release --dart-define=API_BASE_URL=https://api.example.com
flutter build apk --debug
```

## Conventions

- **One responsibility per file.** Add a folder only when the code exists; no empty
  `data/domain/presentation` skeletons.
- **Interfaces where the seam is real.** `ScanService` is an interface because the input
  device varies. Everything else uses plain classes until a second implementation appears.
- **No singletons.** Dependencies come from Riverpod providers, so tests swap them freely.
- **Small diffs on `main`.** Short-lived branches, conventional commits
  (`feat:`, `fix:`, `chore:`, `docs:`, `refactor:`, `test:`), CI must be green before merge.
- **Every visual value comes from tokens.** Colours, radii and type sizes live in
  `astryx_tokens.dart`; widgets never hard-code hex values.

## Open setup items

1. **Backend** - see `docs/DECISIONS.md` §1. Nothing is wired yet on purpose; no point
   adding a client before the schema exists.
2. **Name** - placeholders are `app_*` / `com.placeholder.app*`. Checklist in
   `docs/DECISIONS.md` §6.
3. **GitHub** - repo not created yet; `gh auth login` needed first.
4. **Figtree font** - Astryx's typeface. Drop the TTFs in `packages/app_shared/fonts/`
   and register them in its pubspec to match Astryx exactly.
