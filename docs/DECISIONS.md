# Decisions

Lightweight decision records. Each entry states the choice, the reasoning, and what
would change our mind. Add new ones at the bottom instead of editing history.

---

## 1. Backend and database: Supabase (Postgres), not Firebase

**Recommended, not yet wired.** Supabase is the better fit; Firebase is the wrong
primitive for this domain even though it is free at your scale.

| | Firebase (Spark) | Supabase (Free) |
|---|---|---|
| Model | Document (Firestore) | Relational (Postgres) |
| Free data | 1 GiB, 50k reads/day, 20k writes/day | 500 MB DB, unlimited API requests |
| Server logic | **Cloud Functions need the Blaze plan - card required** | Edge Functions included, no card |
| Reporting | No joins, no aggregates; aggregates are billable reads | Full SQL: joins, window functions, `GROUP BY` |
| Access control | Security rules per document | Row Level Security in the database |
| Realtime | Yes | Yes |
| Exit path | Rewrite required | It is just Postgres |

**Why Postgres.** The domain is inherently relational: tenant -> users -> roles ->
devices -> scan events -> inventory movements. Reports ("stock per location last 7 days",
"who scanned what") are `GROUP BY` queries, not client-side aggregation over thousands of
documents. Firestore would force denormalisation now and a migration later.

**Why RLS matters here.** With several employee accounts on one tenant, permissions belong
in the database, not in client code. `scan_events` policies can scope every read and write
by authenticated user and role - that is Tier 0 logic, updatable without touching the app.

**Cost is not the deciding factor.** 20k Firestore writes/day is plenty for one customer.
The problem is modelling and reporting, and Cloud Functions being paywalled behind a card
on an otherwise free project.

**Use Firebase anyway if:** the app must work offline-first on unreliable warehouse Wi-Fi
(Firestore's offline cache is excellent), or you want FCM push plus Crashlytics in one
place. Even then you can keep Postgres and add FCM alone - push notifications are free and
independent of the database.

**Free-tier caveats:** Supabase free projects pause after 7 days of inactivity (a dashboard
click to resume, and a daily-used app never pauses). Limits on both sides change - re-check
before launch.

---

## 2. UI: shadcn_ui (Astryx dropped)

The UI kit is **`shadcn_ui`** - the Flutter port of shadcn/ui, MIT-licensed. It ships
~60 ready components (button, input, card, badge, dialog, table, toast, ...) plus the
Lucide icon set, so components are imports instead of hand-built widgets.

Astryx (`meta/astryx`) was the original preference, but it is React 19 + StyleX with no
Flutter build - none of its components could run inside a Flutter widget tree. Rather
than re-implement its design language as custom Flutter widgets, we use a Flutter-native
design system.

**What stays ours.** `packages/app_shared/lib/src/theme/app_theme.dart` is the single
theme entry point: brightness, colour scheme, radius and the 4px `Space` scale. Components
read it via `ShadTheme.of(context)`, so palette or radius changes are one file.

**Brand tokens.** Blue `#07366E` is the accent (`primary`, links, focus ring, active nav)
and red `#D61C20` is reserved for problems: destructive actions, out-of-stock, alerts.
Light is the default theme with an off-white `#F7F8FA` page background and white cards;
dark is opt-in via the top-bar toggle, using `#2E6BBF` because the deep blue has too little
contrast on a dark surface. Charts use a blue ramp (`ChartPalette`) rather than random
categorical hues, so red keeps its single meaning. Change the two constants in
`BrandColor` to re-skin the app.

**No Material in our code.** `ShadApp` sits on `package:flutter/widgets.dart`, and our files
import only `flutter/widgets.dart` + `shadcn_ui`. `ShadInput` is built on `EditableText`,
not `TextField`, so the scan field is fully shadcn-styled. Icons come from Lucide, not
Material Icons (`uses-material-design: false`).

**Cost of the choice:** shadcn_ui's component API differs from Material's, and custom
composites are still Flutter work. Nothing else in the stack changes.

---

## 3. Updates: three tiers, not one

| Tier | What changes | Mechanism | User experience |
|---|---|---|---|
| 0 | Logic, limits, roles, copy | Server + remote config | instant, invisible |
| 1 | Any Dart/UI change (~95%) | Shorebird `patch` | silent, next launch |
| 2 | New plugin / permission / SDK | self-hosted APK + in-app updater | "Update available" dialog |
| 3 | Store review | not needed on Android for this customer | - |

Desktop is web, so deploy *is* the update. Android supports tiers 1-2 with no Play Store.
iOS supports neither: Ad Hoc profiles expire in 12 months and Apple 2.5.2 forbids in-app
self-update. iOS distribution means TestFlight or Business Manager, a Mac and a $99/yr
account.

---

## 4. Layering: pure domain, shared UI, thin shells

`app_core` has no Flutter dependency. That keeps domain logic unit-testable in plain Dart
and lets a Dart backend import the same models, so the API contract cannot silently drift.
`app_shared` holds everything Flutter-specific that two apps would otherwise duplicate.
`apps/*` contain only entry points and platform chrome.

**Trigger for splitting further:** when a screen's tests need a database or network double,
introduce a repository interface - not before.

---

## 5. State and dependency injection: Riverpod

Chosen over `setState`/`InheritedWidget` because session, tenant and scan state must be
read from many screens, and because provider overrides make widget tests trivial. Chosen
over BLoC because the boilerplate is not justified at this size.

**Measured benefit:** both apps previously duplicated subscription lifecycle and history
state. It now exists once, in `scanHistoryProvider`.

---

## 6. Renaming the placeholders

1. `name:` in each `pubspec.yaml`, the `app_core:`/`app_shared:` path dependencies, and the
   `workspace:` list in the root pubspec.
2. Android: `applicationId` in `apps/mobile/android/app/build.gradle.kts`.
   iOS: `PRODUCT_BUNDLE_IDENTIFIER` in `apps/mobile/ios/Runner.xcodeproj`.
3. Web: `<title>` and `name`/`short_name` in `apps/web/web/manifest.json`.
4. Dart imports follow package names, so a rename touches every `package:app_core/` import.
   `dart fix` cannot do this - use a search/replace across `lib/` and `test/`.
