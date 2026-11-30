# Auth and identity

Email and password. One person, one account, any number of businesses.

## What the person sees

```
signed out ──▶ Sign in / Create account
                    │
                    ▼
              One more step ──┬──▶ Open a business   (you become its owner)
                              └──▶ Join with a key   (a request, not a join yet)
                    │
                    ▼   (an owner approves the request)
                Dashboard
```

A redeem is a request. The key is spent when it is redeemed, whether or not an
owner approves it later; that keeps a key from being forwarded to a second
person while the first one waits. Until a request is approved the person can
sign out and sign in again, and the pending panel names the business.

The rail shows the business, the person and their role in it. Tapping it opens
the account panel: switch business, open the developer console (if the account
is a developer), check for updates, sign out.

## How it is put together

| Piece | File | Job |
|---|---|---|
| `AuthGate` | `auth/auth_gate.dart` | picks sign-in, onboarding, developer console or the shell; reads two providers |
| `AuthRepository` | `auth/auth_repository.dart` | the only place that speaks Supabase Auth; turns every failure into a sentence |
| `accountProvider` | `auth/auth_providers.dart` | `Account?`, null when signed out; replays the restored session |
| `sessionProvider` | `auth/tenancy/tenancy_providers.dart` | `Session?`: the account, their name and every business they can act in |
| `SignInScreen` | `screens/sign_in_screen.dart` | email + password, sign in or create |
| `OnboardingScreen` | `screens/onboarding_screen.dart` | open a business, redeem a key, watch a pending request |
| `TenancyRepository` | `tenancy/tenancy_repository.dart` | every other row and function the app reads |

Widgets never see `AuthException` or `PostgrestException`. That is why the gate
can be tested with a plain override (`package:app_shared/testing.dart`).

## Identity is not permission

- `profiles` is the person: id and display name. It carries no business and no
  role, so a person who belongs to two businesses has one name and two
  memberships.
- `memberships (business_id, user_id, role, active)` is the permission. Roles
  are `owner` and `employee`, and nothing else.
- `platform_admins` is the developer. It is not a membership and not a claim in
  the token: a client cannot read the table, and the only way to cross tenants
  is through audited `SECURITY DEFINER` functions.

## The database side

Two functions exist because of a chicken and egg: the first business needs a
membership, and a membership needs a business.

| Function | Caller | Does |
|---|---|---|
| `create_business(business_name, owner_name, first_outlet)` | signed in | inserts the business, its first outlet, an `owner` membership and an audit row; returns the new business id |
| `redeem_business_key(key_code, member_name)` | signed in | spends an open key and files a join request with the name typed on the form |

A key can be spent once, and a person cannot join the same business twice. Both
functions are revoked from `anon`.

`business_keys` holds the code (8 hex characters), the role it grants, a
14-day expiry, who created it and who spent it. Any owner can create one, any
owner can revoke an open one, and any owner can approve the request it produced.

An owner cannot read the profile of somebody who is not a member yet, so
`join_requests.member_name` carries the name the invitee typed.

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
  shared quota answered over_email_send_rate_limit on the first attempt. Access
  is already gated by keys and an owner's approval, so confirmation adds
  friction without adding protection. Turn it back on when a real sender
  (Resend) is wired in.
- **Site URL** is https://stockly-demo-drv.pages.dev, so any link Auth sends
  points at the app rather than localhost.
- **Sign-ups: on.** Staff need a login before they can redeem a key. A fresh
  account sees only the onboarding screen; RLS gives it nothing else.

Both live in `supabase/config.jsonc` and are applied with `supabase config push`,
not clicked in the dashboard, so the settings are reviewable in git.

## The developer console

Reachable from the account panel, or from the web entry at `#console`. It is a
separate shell, not a destination in the rail, and it is guarded twice: the
screen asks `am_i_platform_admin()` before it draws, and every function it calls
checks the same table. A directory read is itself audited.

## Not built yet

- Password reset. GoTrue supports it; it needs the site URL and a redirect page.
- Owner-created accounts (no email at all). Needs the service key on a server,
  i.e. an Edge Function.
- Rate limiting on key guesses: the code is 8 hex characters, and the function
  is `security definer`, so it is the one place to add a throttle.
