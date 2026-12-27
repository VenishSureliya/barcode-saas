# Project instructions

Monorepo for GStock: one Flutter codebase that ships as Flutter Web (desktop)
and a native Android app. Read `~/.config/opencode/skill-registry.md` first; it
is the single source of truth for skill selection. This file only narrows that
registry to this repository.

## Activated skills

This project uses these authorities from the registry:

| Discipline | Authority | Where it applies |
|---|---|---|
| Architecture | `architecture-design` | package boundaries, provider shape, module depth |
| Clean code | `clean-code` | Dart idioms win over its Java-era error rules |
| Testing | `tdd` | new behaviour gets a failing test first |
| Interaction design | `ux-design-principles` | navigation, forms, states, dark patterns |
| Data visualisation | `data-visualization-guide` | dashboard charts and stat cards |
| Security | `app-security` | auth, invites, RLS review |
| Release versioning | `semver` | `app-v<name>+<build>` tags |
| Diagramming | `archify` | architecture and flow diagrams |

Disciplines the registry marks **gap** (Flutter, frontend, backend, UI/visual,
design systems, responsive, mobile design, accessibility, UX research,
documentation) have no authority. Say so instead of stretching another skill.

Related but not authorities here:

- `shadcn-ui-flutter` (pub cache, `shadcn_ui 0.61.2`) — component reference only;
  it must match the pinned package version.
- `browser` — inspect the running web build.
- `reverse-engineer-anything` — only for shipped artifacts.

## Stack

- Dart 3.14, Flutter 3.50.1, Riverpod 3 (`Notifier` / `AsyncNotifier`),
  `shadcn_ui 0.61.2`, `lucide_icons_flutter`.
- `packages/core` is Flutter-free domain code. `packages/app_shared` is the
  only Flutter UI layer. `apps/mobile` and `apps/web` are thin entry points.
- Supabase is the backend. Never add `service_role` or a DB password to the
  repo or to a client build.

## Commands

```powershell
flutter pub get
flutter analyze
dart test packages/core
flutter test packages/app_shared
flutter test apps/web
flutter test apps/mobile
flutter run -d chrome --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...
```

All four suites must pass before any commit. There is no root `test/` directory,
so a bare `flutter test` at the repository root finds nothing to run - name the
member, or use the commands CI uses. `flutter analyze` must be clean.

## Design rules

- Light theme is the default; dark is opt-in via the top-bar toggle.
- Blue `#07366E` is the only accent. Red `#D61C20` means a problem or a
  destructive action, and nothing else. Amber is reserved for the update chip.
- Spend colour 60-30-10. The paper `#F7F3EB` (and its quiet rail tone) carries
  roughly 60 % of a screen, the raised card `#FFFDF8` the next 30 %, and blue
  the remaining 10 %. Blue is a rule, a number, a filled control or one lead
  block - never a page-sized fill, and never two large blue blocks on one
  screen. `packages/app_shared/test/palette_test.dart` fails if the accent
  outgrows that budget.
- Use tokens from `app_theme.dart` (`Space`, `AppTheme.radius`, typography
  extension) instead of literal numbers.
- Apply `docs/DESIGN_GUIDELINES.md` (distilled from Impeccable, the Vercel Web
  Interface Guidelines and the Claude Design Auditor) when reviewing or
  building UI. `DESIGN_GUIDELINES.md` remains the design authority.
- Apply `docs/PRODUCT_THINKING.md` for problem framing, low-literacy and money
  clarity rules, feature-bloat gates, terminology and the Now/Next/Later
  roadmap.
- Use `docs/USER_RESEARCH.md` for the five shop personas, ranked findings,
  counter usability-test plan and competitor lessons.
- Off-white paper background (`#F7F3EB`), hairline borders, no drop shadows or
  glass effects.
- Motion: 100 ms feedback, 180–260 ms transitions, respect
  `MediaQuery.disableAnimations`, animate once — never on every rebuild.
- Any chart needs a text equivalent: a `Semantics` summary plus readable
  labels. Colour is never the only signal.
- Touch targets are at least 48×48 logical pixels; text must survive 200 %
  scaling without clipping.

## Workflow

- One branch per feature or update (`feat/…`, `fix/…`, `polish/…`).
- Commit as `venishsureliya@gmail.com`.
- Merge to `main` only after explicit confirmation from the owner.
- `main` is the release branch; do not rewrite history.
- Do not host release assets on GitHub Releases — the repository is private.
- After merging, verify the result with `git show main:<path>`; a PR merge can
  drop a commit that was pushed to the branch at the same moment.
