# Security model

What protects what, and what it cannot protect. Keep this file honest: a claim
here is something the code actually does.

## Secrets

The app holds exactly one long-lived secret: the Supabase **refresh token**.
Everything else that looks like a secret is public by design — the Supabase URL
and publishable key ship inside every APK and every web bundle, and Row Level
Security is what stops an anonymous caller.

| Platform | Where the session lives | What that means |
|---|---|---|
| Android | Keystore, AES-256, hardware-backed where the device has it | Copying the file off the phone yields ciphertext |
| iOS | Keychain, `first_unlock_this_device` | Not synced to another device, not in an iCloud backup |
| Web | `localStorage` (SDK default) | Readable by any script that runs on the origin — see below |

There is no `service_role` key and no database password anywhere in the repo or
in a client build, and CI fails the release if the signing keystore is missing
rather than falling back to a public debug key.

## Transport

Supabase and Cloudflare are TLS-only. The Android client refuses cleartext HTTP
(`usesCleartextTraffic="false"`), so a downgrade is not reachable even on a
captive network.

The web build sends a strict Content-Security-Policy (`apps/web/web/_headers`):
scripts and styles only from the origin, CanvasKit built into the bundle rather
than fetched from a CDN, and network access limited to the Supabase project and
Google's font host (the Flutter engine's fallback glyphs). It also sends HSTS,
`nosniff`, `frame-ancestors 'none'`, a referrer policy and a permissions policy
that denies camera, microphone, location, payment and USB. The policy was
verified against a real build: the app boots with zero violations and zero
third-party requests.

## Data at rest

Supabase encrypts its volumes and backups. The access boundary is Row Level
Security in Postgres, not the client: every table has RLS enabled, `anon` holds
no table privileges, and inserts are scoped with `current_org_id()`. Ledger
inserts also prove the product belongs to the caller's shop, and column grants
make a profile's id and org unchangeable even for its owner. The ledger tables
are append-only, enforced by revoked grants as well as by policy, so a
misconfigured policy fails closed.

There is no local business database. Nothing is cached on disk that the server
would not serve anyway.

## Backups and device transfer

Android backup, cloud backup and device-to-device transfer are all refused
(`allowBackup="false"`, `data_extraction_rules.xml` excludes every domain). A
restored KeePass-style "copy everything" would not decrypt the session anyway,
because the Keystore key never leaves the original device.

## Updates

Two independent checks before anything installs. The APK is hashed while it
streams in and deleted if the SHA-256 does not match `latest.json`; then
Android itself verifies the signature against the installed app's certificate.
A compromised release host can therefore serve a *newer* payload, but not one
the phone will accept.

## What the web build cannot do

A browser has no keystore. Anything the page can decrypt to restore a session,
the page's own JavaScript can decrypt too, so "encrypted storage" on the web is
obfuscation, not protection. The web session therefore keeps the SDK's
behaviour, and the real control is the Content Security Policy: it limits what
can run on the origin in the first place. A stolen token is a stolen session
until it expires or is revoked.

## Not attempted

End-to-end encryption of shop data. It would push key management onto a shop
owner with one phone, break server-side reporting and RLS, and protect against a
threat (a malicious Supabase operator) that this deployment does not face.

## Accepted for now

- **Email confirmation is off.** Anyone can create an account with any address,
  but every new account starts with an empty shop of its own; joining a real
  shop needs a 48-bit invite code, so an unverified address reaches no data.
  Turning confirmation on needs a production SMTP sender, which is its own
  setup step and a way to lock the owner out if it is wrong.
