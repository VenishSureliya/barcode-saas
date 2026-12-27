# Design review guidelines

Distilled from three external design references adopted for GStock:

- [Impeccable](https://github.com/pbakaus/impeccable) — craft floor, polish and adaptive UI.
- [Vercel Web Interface Guidelines](https://github.com/vercel-labs/agent-skills/tree/main/skills/web-design-guidelines) — web interaction, accessibility and platform details.
- [Claude Design Auditor](https://github.com/Ashutos1997/claude-design-auditor-skill) — 19-category design, accessibility, dark-pattern and heuristic audit.

Use this as a review checklist alongside the visual rules in `AGENTS.md` and the
decisions in `docs/DECISIONS.md`. Where a generic rule conflicts with GStock's
committed design language, GStock wins: warm paper `#F7F3EB`, flat surfaces with
hairlines and no shadows or glass, squircle corners, blue `#07366E` as the only
accent, red `#D61C20` only for problems or destructive actions, 48 px targets,
60-30-10 colour budget, the four-module rule-free dashboard, and sentence-case
copy.

## Hierarchy and typography

- One clear lead per page or section; figures dominate and supporting copy stays quiet.
- Body text 14–16 logical px, captions at least 11 px, line height 1.4–1.6.
- Use tabular figures for money and counts; right-align numeric columns.
- Numbers survive 200 % text. Never use `FittedBox(scaleDown)` to shrink
  navigation, labels, cart CTAs, form fields or essential table content back
  down; restack or wrap instead. Reserve scale-down only for extreme numeric
  strings in bordered buttons where the decision log allows it.
- Keep tables, metric strips and cards on the shared `Space`/`AppTheme` tokens;
  do not re-add decorative dash rules or boxed dashboard sections.

## Colour, contrast and states

- AA minimum: 4.5:1 for normal text, 3:1 for large text, icons, focus and
  controls, in both light and dark themes.
- In dark mode use semantic text colours (`theme.link`, `theme.dangerText`,
  `primaryForeground`, full-opacity foreground on filled surfaces), never raw
  `colorScheme.primary` for small text.
- Red is never the only signal: pair it with words or an icon (`Cancelled`,
  `Below reorder`, `Damaged`, alert icon) so colour-blind users get the state.
- Every interactive control has hover, focus, pressed, disabled, loading and
  error states. Disabled controls must remain readable.
- Error toasts use `destructiveForeground` for icon and text on the destructive
  fill; success/info surfaces keep their own readable foreground.

## Layout, responsive and adaptation

- Breakpoints are content-driven; test 320 px, 390 px, desktop (~1280 px) and
  200 % text.
- Stack crowded rows rather than squeezing names into ellipsis: cart basket
  lines, price plan/history rows, metric tables and large-text steppers.
- Safe-area and keyboard insets apply; the persistent cart strip must reserve
  its real height in page bottom padding so it never covers final actions.
- Scrollable pages never hide the last control under fixed chrome; the cart
  strip inset is the canonical example.
- Prefer `Wrap`/stacked rows over fixed-width intrinsic columns at large text.
- Lists keep essential names and amounts readable instead of truncating them.

## Activity feed rows

Compact ledger lines for sales, stock, billing or finance activity: one clear
item and amount per row, tappable to open its record.

- **Who:** an initials avatar carries the actor visually; do not repeat the
  full actor name in every row. Keep the full actor name in the row's
  `Semantics` label and tooltip.
- **What:** an activity label (`Sold item`, `Cancelled sale`) comes from an
  exhaustive `switch` over the activity kind, so adding a sales, stock,
  billing or finance kind fails to compile until its label and semantics are
  written.
- **Which item:** product name(s) lead the row in strong body type and wrap
  freely at large text instead of truncating.
- **Cost or price:** the amount is the emphasised figure, right-aligned, with
  no chevron or arrow. Cancelled amounts are muted and struck through.
- **Status:** write `Paid` or `Cancelled` explicitly. Red is only for a
  cancelled or problem state and is never the sole signal.
- **Meta line:** date and time, outlet name and item count sit in one quiet
  line; add a seller note when a different actor cancelled someone else's sale.
- **Row states and spacing:** each row has its own hover/focus surface with a
  clear vertical gap between rows so surfaces never touch. Keep 48 px minimum
  targets, a 2 px `scheme.ring` focus border, and 100 ms hover feedback.
- **Accessibility and 200 % text:** one full-sentence `Semantics` label names
  the actor, activity, item, outlet, time, status and amount. At large text the
  amount stacks under the details and copy wraps without ellipsis or clipping.

## Forms, dialogs and recovery

- Every field has a persistent visible label above it; placeholders are examples,
  not labels. Labels stay visible after typing and are not announced twice.
- Give every input and icon-only control one accessible name (`FieldSemantics`,
  `AppTextField`, `AppField`, `Semantics`).
- Validate inline near the field, focus the first invalid field on submit, and
  keep a live-region summary for assistive tech.
- Busy buttons disable and show present-participle progress copy with `…`
  (`Signing in…`, `Saving…`, `Recording…`, `Preparing…`, `Checking…`). Never use
  `...` or question marks for loading states.
- Dialogs with editable text do not dismiss on scrim tap or system back; keep
  explicit Cancel/Close controls. Destructive confirmations name the action.
- Unsaved forms guard Cancel, Back and system back with a `Keep editing` /
  `Discard` confirmation. The route-level `LeaveGuard` and `PopScope` must agree
  so a single discard dialog appears.
- Empty states distinguish first use from no results and offer a way forward
  (`Add product`, `Clear search`, `Clear filters`).
- User-facing errors never print raw exception text; map failures through
  `failureMessage`/`readFailureMessage` and offer recovery (`Try again`).

## Accessibility and semantics

- Flutter Web enables semantics at startup (`ensureSemantics`) and keeps the
  handle alive for the session.
- Headings use `Semantics(header: true)`; async changes use live regions; charts
  and barcodes keep text equivalents; decorative marks are excluded.
- Keyboard focus is always visible: 2 px `scheme.ring` squircle border on
  controls, rows, cart chip and business switcher.
- Touch targets are at least 48×48 logical px everywhere, including desktop rail
  items, popover rows and stepper buttons.
- Icon-only controls have descriptive semantics including context
  (`Increase order quantity for <product>`).
- Logical reading order, visible labels, and no colour-only state.

## Motion

- Use only the shared `Motion` durations and `Motion.of`/`Motion.reduced`.
- Motion explains feedback, state change or continuity; no decorative loops.
- Under reduced motion state changes are immediate and still visible. Hover
  never moves the target.

## Platform and browser details

- `index.html` declares `lang`, paper `theme-color` and matching manifest colours;
  routed pages update document title/theme-colour through `Title` and
  `AppPlatformChrome`.
- Dark mode persists per device and updates Android system bars plus web
  theme-color/color-scheme/background.
- Pull-to-refresh copy is never used on Flutter Web where refresh is disabled;
  provide an explicit retry control.
- Dates and money use shared formatters; keep Indian grouping (`formatPaise`)
  unless product scope changes.

## Review workflow

When reviewing a screen or shared widget, check:

1. Can a first-time user read the primary figure/action in one glance?
2. Does every state exist: loading, empty, error, success, busy, disabled, long
   copy and 200 % text?
3. Does keyboard focus stay visible, and does a screen reader hear one clear
   name per control?
4. Does any fixed chrome cover content or any `FittedBox` undo the user's text
   scale?
5. Are contrast, target size, colour-only signals and reduced motion respected?
6. Does the change preserve GStock's flat paper/blue/red/squircle rules and the
   60-30-10 palette test?
7. Is the fix at the shared component level so every screen benefits and a
   regression test guards the user-visible outcome?
