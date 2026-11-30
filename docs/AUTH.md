# Auth

Email and password. No public data, no anonymous reads except the heartbeat.
Accounts are created by the person themselves, then tied to exactly one shop by
either creating it or redeeming an invite code.

## What the person sees

```
signed out â”€â”€â–¶ Sign in / Create account
                    â”‚
                    â–¼   (session, but no profile yet)
              One more step â”€â”€â”¬â”€â”€â–¶ Start your shop   (you become owner)
                              â””â”€â”€â–¶ Join a shop       (invite code)
                    â”‚
                    â–¼
                Dashboard
```

The rail shows their name, role and shop. Tapping it opens the account panel:
sign out, and - for owners and managers - a one-time invite code for a teammate.

## How it is put together

| Piece | File | Job |
|---|---|---|
| `AuthGate` | `auth/auth_gate.dart` | picks sign-in, onboarding or dashboard; reads two providers and nothing else |
| `AuthRepository` | `auth/auth_repository.dart` | the only place that imports the Supabase SDK; turns every failure into a sentence |
| `accountProvider` | `auth/auth_providers.dart` | `Account?`, null when signed out; replays the restored session |
| `membershipProvider` | `auth/auth_providers.dart` | `Membership?`, null while not in a shop |
| `SignInScreen` | `screens/sign_in_screen.dart` | email + password, sign in or create |
| `OnboardingScreen` | `screens/onboarding_screen.dart` | start a shop or redeem a code |

Widgets never see `AuthException` or `PostgrestException`, and no screen knows
the SDK exists. That is why the gate can be tested with a plain override
(`package:app_shared/testing.dart`).

## The database side

Two `security definer` functions exist because of a chicken and egg: RLS needs a
profile to decide anything, and a profile needs an org.

| Function | Caller | Does |
|---|---|---|
| `create_org(org_name, owner_name)` | signed in, no profile | inserts the org and the caller's `owner` profile |
| `claim_invite(code, name)` | signed in, no profile | consumes a one-time invite, inserts the profile with the invite's role |

Both raise if the caller already has a profile, so neither can be replayed to
move between shops. Both are revoked from `anon`.

`invites` holds the code (8 hex characters), an optional pinned email, the role
granted, a 14-day expiry and who used it. Only owners and managers can read or
create them, and only inside their own org.

## Configuration

Two `--dart-define` values, both public:

```
SUPABASE_URL=https://vvudnolnlddzeiybcjbq.supabase.co
SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
```

Without them the app shows a "Backend not configured" screen instead of
crashing. `scripts/build-web.ps1`, `scripts/build-android.ps1` and both workflows
pass them; for a local run:

```powershell
flutter run -d chrome `
  --dart-define=SUPABASE_URL=https://vvudnolnlddzeiybcjbq.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
```

## Project settings that matter

- **Confirm email: off, for now.** With it on, every new staff login waits for
  an email that Supabase's built-in SMTP sends slowly and often into spam - the
  shared quota answered over_email_send_rate_limit on the first attempt.
  Access is already gated by invite codes, so the confirmation adds friction
  without adding protection. Turn it back on when a real sender (Resend) is
  wired in.
- **Site URL** is https://stockly-demo-drv.pages.dev, so any link Auth sends
  points at the app rather than localhost.

Both live in supabase/config.jsonc and are applied with supabase config push,
not clicked in the dashboard, so the settings are reviewable in git. The rest of
that file is aligned with the project defaults on purpose: a push only changes
what we mean to change.
- **Sign-ups: on.** Staff need to create a login before redeeming a code. A
  fresh account sees only the onboarding screen; RLS gives it nothing else.

## Not built yet

- Password reset. GoTrue supports it; it needs the site URL and a redirect page.
- Owner-created accounts (no email at all). Needs the service key on a server,
  i.e. an Edge Function, and a paid decision to make those free.
- Editing roles, revoking invites, removing a member.
- Rate limiting on invite code guesses: the code is 8 hex characters, and the
  function is `security definer`, so it is the one place to add a throttle.
