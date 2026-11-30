# Releasing and updates

How the demo becomes a live system, and which changes reach a phone without a cable.
Prices and limits are the free tiers as of November 2026; confirm on the vendor page
before relying on them.

## The three tiers, concretely

| Tier | What changes | Mechanism | Who acts | Limits |
|---|---|---|---|---|
| 0 | Logic, rules, roles, copy, reports | Supabase migrations / Edge Functions | nobody, instant | 500 MB DB, 50k MAU |
| 1 | Dart/UI code (~95% of changes) | `shorebird patch android` | nobody, next launch | Dart only, 5k patch installs/mo |
| 2 | Plugins, permissions, native, engine, assets | signed APK + in-app updater | one "Install" tap | Android requires consent |

**Web is outside the tiers.** Every merge to `main` deploys the web build, so desktop is
always current. No store, no versioning.

**Tier 2 cannot be fully silent on a normal phone.** Android only allows unattended
installs when the app is the device owner (company-owned phones provisioned with
`adb shell dpm set-device-owner ...`), a system app, or installed from Play. For a normal
phone the first update asks once for "allow installs from GStock" and opens the system
installer; later releases reuse that grant and only need the installer's Install tap.
That is an Android policy boundary, not a missing feature.

## Hosting map (all free)

| Piece | Service | Free tier | Catch |
|---|---|---|---|
| Database, auth, API | Supabase | 500 MB, 50k MAU, 5 GB egress, 2 projects | pauses after 7 days of low DB activity |
| Web app | Cloudflare Pages | 500 builds/mo, unlimited bandwidth | needs a Cloudflare account |
| APK + `latest.json` | Cloudflare Pages (`stockly-releases`) | free, 25 MiB per file | the 17 MB APK leaves ~8 MB of headroom |
| Dart patches | Shorebird Hobby | 5,000 patch installs/mo | patches cannot change native code |
| CI | GitHub Actions | 2,000 min/mo (private repo) | builds use ~5-10 min each |

Supabase pausing is the only real operational risk: a scheduled GitHub Action runs one
trivial query every three days, which counts as activity and keeps the project awake.
Paid plans remove the pause but cost $25/month.

## Pipelines

All of this lives in `.github/workflows/`, and nothing deploys from a feature branch.

1. **Pull request** - format, analyze, all tests, web build. No deploy.
2. **Merge to `main`** - deploy web to Cloudflare Pages. Supabase migrations are
   not applied by CI: no Supabase CLI or access token is configured for the repo.
   Apply them by hand before the deploy that needs them:

   ```powershell
   supabase db push            # local migrations -> linked project
   supabase config push        # auth/site settings from supabase/config.jsonc
   ```

3. **Dart fix** - `shorebird patch android --release-version=<version>`; devices pick it
   up on the next launch and run it the launch after.
4. **Native/plugin change** - bump `version` in `apps/mobile/pubspec.yaml`, tag
   `app-v<version>`, and `.github/workflows/release-android.yml` builds the APK, writes
   `latest.json`, and deploys both to the `stockly-releases` Pages site. Phones show
   "Update available". The workflow refuses a tag that does not equal
   `app-v<version from pubspec>`, so commit the bump before tagging. The tag message is
   copied into `notes`, so write it for the person holding the phone:

   ```powershell
   git tag -a "app-v0.1.0+5" -m "Faster scanning; the sales screen remembers your last filter"
   ```

The `stockly-releases` Pages project is created once, not per release. If it is ever
deleted, recreate it and deploy an empty folder before the next tag:

```powershell
npx wrangler pages project create stockly-releases --production-branch=main
```

### Tier 2 update contract

`latest.json`, served over HTTPS next to the APK. The stable address is
`https://stockly-releases.pages.dev/latest.json` - a tiny Pages site that is replaced in
full on every release, so the URL never changes:

```json
{
  "versionCode": 42,
  "versionName": "0.4.2",
  "apkUrl": "https://stockly-releases.pages.dev/stockly.apk",
  "sha256": "<hex digest>",
  "sizeBytes": 17720902,
  "notes": "Adds purchase orders"
}
```

The app checks on launch and from "Check for updates" in the account panel, compares
`versionCode`, streams the download, verifies SHA-256 and discards anything that does not
match, then opens the system installer. The build number sits under the wordmark in the
header and the sidebar; the moment a newer one is published it turns into an amber
"Update available" chip that runs the same download-then-install in one tap.
Android itself refuses an APK signed with a
different key, so a hijacked download cannot replace the app. It needs
`REQUEST_INSTALL_PACKAGES` and a one-time "Install unknown apps" permission.

### Signing

One keystore for the lifetime of the product. Losing it means every user must uninstall
before the next update; changing it does the same. The same certificate signs Shorebird
releases, Tier 2 APKs and anything uploaded to Play.

The key was generated on 2026-11-29 and lives at `D:\stockly-signing\stockly-release.jks`
(on this machine only; keep an offline copy). Certificate SHA-256:

```
C9:57:93:62:20:36:A0:D9:DF:83:23:2A:0B:8A:EA:67:41:E9:05:CE:51:DF:9E:E3:D2:A9:6B:FE:41:41:33:67
```

Alias `stockly`, PKCS#12, RSA 2048, valid ~33 years. `release-android.yml` rebuilds the
keystore from four repository secrets on every run and refuses to build without them:

| Secret | Contents |
|---|---|
| `SIGNING_KEYSTORE_BASE64` | the `.jks`, base64-encoded |
| `SIGNING_KEYSTORE_PASSWORD` | store password |
| `SIGNING_KEY_ALIAS` | `stockly` |
| `SIGNING_KEY_PASSWORD` | key password (same, PKCS#12) |

For a local release build, write `apps/mobile/android/key.properties` (gitignored) and
Gradle picks it up. Without it the release build **stops** before packaging: a debug key
is per machine and public, so a debug-signed APK can never be updated, and anyone could
sign a payload the phone accepts as the same app. Debug builds (`flutter run`) are
unaffected; a release build you will never install can opt in deliberately with
`-PallowDebugSigning=true`:

```properties
storeFile=D:\\stockly-signing\\stockly-release.jks
storePassword=<store password>
keyAlias=stockly
keyPassword=<key password>
```

Check what an APK is signed with:

```powershell
& "$env:JAVA_HOME\bin\keytool.exe" -printcert -jarfile apps\mobile\build\app\outputs\flutter-apk\app-release.apk
```


## Installing 0.1.0+7 over 0.1.0+6 (package id change)

From `0.1.0+7` the package is `com.gstock.app`; up to +6 it was
`com.placeholder.app_mobile`. Android identifies an app by that string, so +7
installs **beside** the old app, not over it. Nothing can upgrade across package
names, so the old entry is removed by hand once.

| | |
|---|---|
| Kept | the Supabase account, shop, invites and every server row - they belong to the login, not the APK |
| Kept | the signing certificate, so the new APK is signed by the same key |
| Not kept | the saved login inside the old app (per-package storage); sign in once |
| Not kept | Android's per-app grants, including "Install unknown apps" |

Three ways to install, easiest first:

1. **From the old app.** Tap the amber "Update available" chip. It downloads the
   APK from `latest.json`, verifies SHA-256 and opens the installer. The result is
   a second app called GStock. Sign in, check the dashboard, then long-press the
   old icon and uninstall it.
2. **Over USB**, from the repository root:

   ```powershell
   adb install apps\mobile\build\app\outputs\flutter-apk\app-release.apk
   adb uninstall com.placeholder.app_mobile
   ```

3. **Manually.** Open https://stockly-releases.pages.dev/stockly.apk on the phone,
   install it, then remove the old icon.

Check what is installed:

```powershell
adb shell pm list packages | Select-String 'gstock|placeholder'
```

After cleanup only `com.gstock.app` remains. If both appear, the old one was not
removed yet; nothing is broken, but it will keep offering the same update.

The tag message becomes the note shown in the update dialog, so write it for the
person holding the phone:

```powershell
git tag -a "app-v0.1.0+7" -m "GStock: new name, same shop. Install this update, sign in once, then remove the old icon. Your account and stock stay as they are."
git push origin "app-v0.1.0+7"
```

The workflow refuses any tag that is not exactly `app-v0.1.0+7`.

## Size budget

The app is a dashboard and a scanner; it has no business being 50 MB. Measured on arm64
release builds with the flags that ship (`--target-platform android-arm64 --obfuscate
--split-debug-info=build/symbols`):

| Build | Size | Notes |
|---|---|---|
| Universal APK (3 ABIs, no trimming) | 49.7 MB | what `flutter build apk` gives by default |
| arm64 APK, demo only (0.1.0+2) | 16.4 MB | `libflutter.so` alone is 10.8 MB |
| arm64 APK, auth + updates (0.1.0+3) | **16.9 MB** | 17,721,498 bytes |
| Dart patch | ~1 MB | replaces `libapp.so` only |

Where the 16.9 MB goes: engine 10.8, app code 4.7, Android classes 0.8, assets 0.5
(plus copies of `libdartjni.so` for the other ABIs that the JNI package always ships).

The auth layer cost 0.5 MB (`supabase_flutter`: five native plugins, of which only
`shared_preferences` and `url_launcher` actually ship code). The in-app updater adds
596 bytes. Without `--obfuscate` the same build measures 17.8 MB (18,703,942 bytes) -
symbol names are the difference, which is why releases keep the flag.

Rules that keep it there:

- **One ABI per device, not all three.** `--target-platform android-arm64` removes the
  armeabi-v7a and x86_64 copies of the engine, which is where 33 MB of the universal APK
  went. Ship armv7 only if a 32-bit phone actually turns up.
- **Subset the icon fonts.** `trimIconFonts()` in each `main()` makes the tree shaker cut
  the six Lucide weights the dashboard never draws, from ~3.2 MB of glyphs to 5 KB.
  Called once, no runtime cost.
- **`--obfuscate --split-debug-info=build/symbols`** strips Dart symbol names. Keep the
  symbols directory per release (CI artifact) or stack traces are unreadable.
- **Patch with the same flags as the release**, or Shorebird refuses the patch
  (`--build-flag-diffs`). No `--target-platform` on `patch`: it inherits the release.

Commands:

```powershell
# The Supabase values are public and must match between release and patch,
# otherwise a patched build talks to a different project. The manifest URL is
# what makes the update button appear; without it the app updates only through
# Shorebird.
$defines = @(
  '--dart-define=SUPABASE_URL=https://vvudnolnlddzeiybcjbq.supabase.co',
  '--dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_StpMnZAHCmowtoOfW8gZLA_P_PEUf6p',
  '--dart-define=UPDATE_MANIFEST_URL=https://stockly-releases.pages.dev/latest.json'
)

# release (once per native change)
shorebird release android --artifact apk --target-platform android-arm64 `
  --obfuscate --split-debug-info=build/symbols @defines

# patch (Dart only, same flags)
shorebird patch android --release-version=0.1.0+2 `
  --obfuscate --split-debug-info=build/symbols @defines
```

Web is different because the browser downloads files on demand. A first visit pulls
`main.dart.js` (3.0 MB, ~0.8 MB brotli) and CanvasKit (7 MB, cached by the browser); the
remaining 30 MB in `build/web` is renderer variants no single browser asks for. With
`--web-content-hash` the filenames change only when their bytes do, so a repeat visitor
after a deploy downloads the diff, not the app.

## 2026 caveats

- **Package id.** Up to `0.1.0+6` the APK was `com.placeholder.app_mobile`; from
  `0.1.0+7` it is `com.gstock.app`. Android treats those as different apps, so install
  +7 once (the old app's update prompt still works) and then uninstall the old entry.
  Every later release updates normally.
- **Shorebird baseline.** The APK currently on the Redmi was built with plain Flutter, so
  it cannot receive patches. We install one Shorebird-built APK (still over USB, once);
  after that Dart updates are OTA.
- **Patch timing.** A patch downloads on one launch and applies on the next. The first
  launch after publishing still runs the old code.
- **Android developer verification.** Google is rolling out registration requirements
  for sideloaded apps region by region (2026-2027). ADB installs stay exempt. When it
  reaches India, register the package name and signing key; until then nothing changes.
- **Play Store alternative.** $25 once, handles silent updates and verification for you.
  Not required for one customer, but the least-friction path if the app is ever handed to
  people who will not tap through sideload warnings.
- **iOS.** Still unsolved: needs a Mac and $99/year, and Apple forbids in-app self-update.
  TestFlight or Business Manager.

## Rollout order

| Phase | Work | Blocked on |
|---|---|---|
| A | Web demo online via Cloudflare Pages | done — https://stockly-demo-drv.pages.dev |
| B | Supabase project, schema, RLS, keep-alive, client wiring | Supabase account |
| C | CI: PR checks, web deploy, migrations | done — PR checks and web deploy; migrations run by hand until a CLI token exists |
| D | Shorebird baseline + patch drill on the Redmi | done - app `Stockly`, org `venish-sureliya` |
| E | Tier 2 updater, signed APK releases, install flow | keystore (updater and release workflow are in place) |

Each phase is its own branch and PR. Nothing merges to `main` without approval.

## Shorebird setup (already done)

| Value | Where |
|---|---|
| app id | `apps/mobile/shorebird.yaml` (not a secret, committed) |
| organisation | `venish-sureliya`, org id `64092` |
| patch signing | Shorebird-managed key |
| release 0.1.0+1 | universal, 49.7 MB - superseded, never installed |
| release 0.1.0+2 | arm64, 16.4 MB - the baseline on the Redmi |

The CLI lives in `%USERPROFILE%\.shorebird` and carries its own Flutter (3.50.1, the
version this repo pins). `shorebird` must be called from `apps/mobile`, and it needs
`ANDROID_HOME` plus `JAVA_HOME` on PATH like any other Android build.

## Patching (tier 1)

A Dart-only fix does not need a new APK:

1. Merge the fix to `main`.
2. Actions -> **Patch Android** -> Run workflow. Enter the version the phone is
   running (`0.1.0+8`) and a note.
3. The phone downloads the patch on one launch and applies it on the next. No
   tap, no update prompt.

The workflow fails when `SHOREBIRD_TOKEN` is missing or the key is wrong, because
a patch that silently never uploads is worse than a red build. It also fails if
the Dart defines differ from the release (`--allow-build-flag-diffs` stays off):
a patched build must talk to the same Supabase project as the APK around it.

Patches are built **only** by this workflow, on the same `ubuntu-latest` image
that built the release. Android's R8 pass renames classes differently on another
machine - an unchanged checkout built here on Windows reported 7,725 breaking
differences - and Shorebird stops rather than publish a patch whose native code
does not match. So `shorebird patch` must not be run locally. To check a release
is patchable without uploading anything, run the same workflow with **dry run**
ticked.

Tier 1 covers Dart and assets. A new plugin, permission, Android class or engine
change is tier 2: bump `version:` in `apps/mobile/pubspec.yaml` and push a tag.
`release-android.yml` builds that tag with Shorebird, so every published APK
starts life patchable. `scripts/build-android.ps1 -Release` is a plain Flutter
build for local testing and, because it is not a Shorebird release, can never
receive a patch.

## Inputs needed

- Supabase account + organisation, then a project and its DB password / access token.
- Shorebird API key at https://console.shorebird.dev/account/api-keys, stored as the
  repository secret `SHOREBIRD_TOKEN`. The release and patch workflows stop without it.
- Signing keystore: I can generate it; you keep the file and passwords. Needed before
  the first real customer install, not before the patch drill.
- Decision: normal phones (one-tap Tier 2) or company-owned phones (device owner, silent).
