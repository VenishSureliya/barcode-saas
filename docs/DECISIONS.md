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

## 2. UI: port Astryx tokens, not Astryx components

Astryx (`meta/astryx`) is **React 19 + StyleX**, distributed as npm packages
(`@astryxdesign/core`, `@astryxdesign/theme-*`). It has no Flutter build and no plans for
one. Its 150+ components cannot run inside a Flutter widget tree.

What is portable is the design language. `packages/app_shared/lib/src/theme/astryx_tokens.dart`
reproduces the values from `@astryxdesign/theme-neutral@0.7.17` `theme.css`:
semantic colours for light/dark, the radius scale, the spacing unit, and both type ramps -
including Astryx's deliberate size increase on touch devices.

**Options considered**

1. *Keep Flutter, mirror Astryx as tokens + hand-built widgets.* **Chosen.** Preserves one
   codebase for desktop and mobile, which is the project's core requirement. A SaaS needs
   roughly 20 components, not 150.
2. *Switch web to React/Next + Astryx.* Gets the real components, but mobile then needs
   React Native or a webview - losing the shared-code guarantee and the fast native scanner.
3. *Flutter + a lookalike UI kit.* No Astryx fidelity and an extra dependency.

**Cost of the choice:** every Astryx component you want (table, dialog, toast, date picker)
is Flutter work rather than an import. Budget for it.

**Would change our mind:** if the customer demands component-parity with Meta's internal
tooling, or if the mobile scanner requirement disappears.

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
