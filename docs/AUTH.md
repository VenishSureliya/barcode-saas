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
the account panel: switch business, switch account, open the developer console
(only when the account is a developer), check for updates, sign out.

## Several accounts on one device

A phone or a browser can hold more than one account, the way Google and
Instagram do, and the switcher lives in the same panel as the business switcher.

- Choosing **Add another account** keeps the live session and shows the sign-in
  form over it. Cancelling returns to the account that was already there; a
  successful sign-in leaves both accounts in the vault.
- **Switch account** hands Supabase a session the device already holds, so no
  password is typed again. A refresh token that the server has rotated or
  revoked is dropped from the list instead of failing the switch.
- **Sign out** ends the account in the panel and, when other accounts remain,
  the most recent one takes over. Only the last account lands on the sign-in
  form.

The vault is `jsonEncode(Session.toJson())` per account, in the Keystore on a
phone (`KeychainStore`) and in `localStorage` on web - the same exposure the
single token already has there. It is refreshed on every auth event, because a
stale refresh token is the difference between a silent switch and a password
prompt. `recoverSession` swaps sessions; `signOut` is never used to park one,
because it revokes the saved refresh token server-side.

## How it is put together

| Piece | File | Job |
|---|---|---|
| `AuthGate` | `auth/auth_gate.dart` | picks sign-in, onboarding, developer console or the shell; owns the console guard |
| `AuthRepository` | `auth/auth_repository.dart` | the only place that speaks Supabase Auth; turns every failure into a sentence |
| `accountProvider` | `auth/auth_providers.dart` | `Account?`, null when signed out; replays the restored session |
| `linkedAccounts` | `auth/linked_accounts.dart` | the vault of sessions this device can switch to, and the switch itself |
| `AccountDialog` | `auth/account_dialog.dart` | the panel: accounts, add, switch, console, updates, sign out |
| `sessionProvider` | `auth/tenancy/tenancy_providers.dart` | `Session?`: the account, their name and every business they can act in |
| `SignInScreen` | `screens/sign_in_screen.dart` | email + password, sign in, create, or add a second account |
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

`dev@stocklyshop.in` is the platform developer. It is an ordinary email and
password account, so the owner signs in with it on the same form as any other
account and then links it to the owner login through **Add another account**.

The console is reachable from the account panel, or from the web entry at
`#console`. It is a separate shell, not a destination in the rail, and it is
guarded three times:

1. `AuthGate` draws it only when `am_i_platform_admin()` is true. An account that
   is not a developer falls through to the business app, even on a bookmarked
   `#console`, and the panel never offers the row at all.
2. An admin account with no business of its own lands in the console instead of
   the onboarding form - that account exists to run the platform, not to open a
   shop.
3. Every function the console calls checks the same table. A directory read is
   itself audited.

`20261202120000_developer_account.sql` creates the profile row, grants
`platform_admins` to that address and revokes it from the owner's login. It is a
no-op if the Auth user does not exist yet, so it can never lock the owner out.

## Not built yet

- Password reset. GoTrue supports it; it needs the site URL and a redirect page.
- Owner-created accounts (no email at all). Needs the service key on a server,
  i.e. an Edge Function.
- Rate limiting on key guesses: the code is 8 hex characters, and the function
  is `security definer`, so it is the one place to add a throttle.
