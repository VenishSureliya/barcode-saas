#!/usr/bin/env bash
# Proves what a phone would download, without a phone.
#
# Reads the published manifest, downloads the APK it points at, and checks that
# the bytes match the advertised SHA-256, that the version is the one intended,
# and that the APK is signed by the release key. Anything else means an
# installed copy either cannot update or would update to a different binary.
#
# Usage:
#   MANIFEST_URL=https://stockly-releases.pages.dev/latest.json \
#   EXPECTED_CERT_SHA256=<digest> VERSION_CODE=9 scripts/verify-release.sh
#
# Pages can answer with the previous deployment for a few seconds after a
# publish, so the check polls. Set ATTEMPTS=1 for a one-shot check.
# Windows note: Git Bash's native curl and python take relative paths only,
# which is why the script works inside the temp directory instead of passing
# /tmp paths to them.

set -euo pipefail

MANIFEST_URL=${MANIFEST_URL:?set MANIFEST_URL}
EXPECTED_CERT_SHA256=${EXPECTED_CERT_SHA256:?set EXPECTED_CERT_SHA256}
VERSION_CODE=${VERSION_CODE:-}
ATTEMPTS=${ATTEMPTS:-20}
INTERVAL=${INTERVAL:-15}
BUST=${BUST:-$RANDOM}
PY=${PYTHON:-python3}

start=$PWD
work=$(mktemp -d)
trap 'cd "$start" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
cd "$work"

apksigner_path() {
  if [ -n "${APKSIGNER:-}" ]; then echo "$APKSIGNER"; return; fi
  local sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
  if [ -z "$sdk" ]; then return 1; fi
  # Highest build-tools wins; apksigner ships with the platform tools.
  local dir
  dir=$(ls -d "$sdk"/build-tools/*/ 2>/dev/null | sort -V | tail -1) || return 1
  [ -n "$dir" ] || return 1
  # Windows installs apksigner as a .bat shim; Linux ships a shell script.
  for name in apksigner apksigner.bat; do
    if [ -f "$dir$name" ]; then printf '%s%s' "$dir" "$name"; return; fi
  done
  return 1
}

json() { "$PY" -c "import json;print(json.load(open('served.json'))['$1'])"; }

matched=""
for attempt in $(seq 1 "$ATTEMPTS"); do
  if curl -fsS -m 60 "$MANIFEST_URL?verify=$BUST" -o served.json &&
     curl -fsS -m 300 "$(json apkUrl)?verify=$BUST" -o served.apk; then
    served_code=$(json versionCode)
    want=$(json sha256)
    got=$(sha256sum served.apk | cut -d' ' -f1)
    if [ "$got" = "$want" ] && { [ -z "$VERSION_CODE" ] || [ "$served_code" = "$VERSION_CODE" ]; }; then
      matched="yes"
      break
    fi
    echo "attempt $attempt: manifest says $served_code, served sha256 $got (want $want)"
  else
    echo "attempt $attempt: not published yet"
  fi
  [ "$attempt" -lt "$ATTEMPTS" ] && sleep "$INTERVAL"
done

if [ -z "$matched" ]; then
  echo "FAIL: the published manifest and APK disagree${VERSION_CODE:+, or the version is not $VERSION_CODE}." >&2
  exit 1
fi

echo "manifest: versionCode ${VERSION_CODE:-$served_code}, sha256 matches the served APK ($(wc -c < served.apk) bytes)"

signer=$(apksigner_path) || {
  echo "FAIL: no apksigner. Set APKSIGNER or ANDROID_HOME." >&2
  exit 1
}

# apksigner's certificate report is stable in its label but not in surrounding
# whitespace or flag combinations across build-tools versions, so parse the
# digest out of whatever it printed and show the report if there is none.
report=$("$signer" verify --print-certs served.apk 2>/dev/null || true)
if ! printf '%s' "$report" | grep -qi 'sha-256 digest'; then
  report=$("$signer" verify --verbose --print-certs served.apk 2>/dev/null || true)
fi
cert=$(printf '%s\n' "$report" | grep -i 'sha-256 digest' | head -1 |
  sed 's/.*[Dd]igest:[[:space:]]*//' | tr -d '[:space:]')

if [ -z "$cert" ]; then
  echo "FAIL: could not read the signing certificate from the APK." >&2
  printf '%s\n' "$report" >&2
  exit 1
fi

if [ "$cert" != "$EXPECTED_CERT_SHA256" ]; then
  echo "FAIL: signed by $cert, not the release key." >&2
  exit 1
fi
echo "signature: release key ${cert:0:16}..."
echo "OK: an installed copy will accept this update."
