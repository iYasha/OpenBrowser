#!/bin/bash
# Tests Sparkle binary delta generation in scripts/appcast.sh:
#   1. Without OPENBROWSER_DELTA_PREV_APPS: emits the standard full-update feed with no <sparkle:deltas>.
#   2. With OPENBROWSER_DELTA_PREV_APPS (newline-separated, including paths with spaces): generates and signs
#      a valid .delta patch, verifies BinaryDelta apply reproduces the new app, and checks appcast.xml.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/fetch-sparkle.sh >/dev/null
DIR="$(mktemp -d /tmp/openbrowser-appcast-deltas.XXXXXX)"
trap 'rm -rf "$DIR"' EXIT

# Throwaway Ed25519 key (32-byte seed) so nothing touches the user's login keychain.
unset OPENBROWSER_RELEASE
export SPARKLE_PRIVATE_KEY="$(openssl rand -base64 32)"
export OPENBROWSER_UPDATE_URL="https://example.test/releases/v0.2.0/OpenBrowser.zip"

STUB_BIN="$DIR/OpenBrowser"
printf 'int main(void) { return 0; }\n' | cc -arch arm64 -x c - -o "$STUB_BIN"

make_stub_app() {
  local app="$1" ver="$2" build="$3" payload="$4"
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
  cp "$STUB_BIN" "$app/Contents/MacOS/OpenBrowser"
  printf '%s\n' "$payload" > "$app/Contents/Resources/payload.txt"
  cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.iyasha.openbrowser</string>
<key>CFBundleExecutable</key><string>OpenBrowser</string>
<key>CFBundleShortVersionString</key><string>$ver</string>
<key>CFBundleVersion</key><string>$build</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
</dict></plist>
PLIST
}

OLD_APP="$DIR/Previous Builds/OpenBrowser Previous.app"
NEW_APP="$DIR/New/OpenBrowser.app"
make_stub_app "$OLD_APP" "0.1.9" "202612010001" "old-content"
make_stub_app "$NEW_APP" "0.2.0" "202612050002" "new-content"

# 1. Deltas disabled: full-update feed only, no <sparkle:deltas>.
OUT_FULL="$DIR/out-full"
mkdir -p "$OUT_FULL"
ditto -c -k --keepParent "$NEW_APP" "$OUT_FULL/OpenBrowser.zip"
unset OPENBROWSER_DELTA_PREV_APPS
OPENBROWSER_STABLE_VERSION=0.2.0 scripts/appcast.sh "$OUT_FULL/OpenBrowser.zip" "$NEW_APP" >/dev/null
! grep -q "<sparkle:deltas>" "$OUT_FULL/appcast.xml" || { echo "FAIL: unexpected <sparkle:deltas> when disabled" >&2; exit 1; }
grep -q 'url="https://example.test/releases/v0.2.0/OpenBrowser.zip"' "$OUT_FULL/appcast.xml" || { echo "FAIL: missing full enclosure" >&2; exit 1; }
echo "ok: full-update feed without OPENBROWSER_DELTA_PREV_APPS"
for feed in "$OUT_FULL"/appcast*.xml; do
  scripts/sparkle-sign.sh --verify "$feed"
  sed 's/0\.2\.0/9.9.9/g' "$feed" > "$DIR/edited.xml"
  if scripts/sparkle-sign.sh --verify "$DIR/edited.xml" >/dev/null 2>&1; then
    echo "FAIL: modified appcast validated" >&2
    exit 1
  fi
done
echo "ok: signed feeds reject edits"

# 2. Deltas enabled with spaces in previous app path (plus a duplicate build that should be skipped).
OUT_DELTA="$DIR/out-delta"
mkdir -p "$OUT_DELTA"
ditto -c -k --keepParent "$NEW_APP" "$OUT_DELTA/OpenBrowser.zip"
OPENBROWSER_STABLE_VERSION=0.2.0 OPENBROWSER_DELTA_PREV_APPS="$(printf '%s\n%s\n' "$OLD_APP" "$NEW_APP")" \
  scripts/appcast.sh "$OUT_DELTA/OpenBrowser.zip" "$NEW_APP" >/dev/null

DELTA_FILE="$OUT_DELTA/OpenBrowser-from-202612010001.delta"
[ -s "$DELTA_FILE" ] || { echo "FAIL: delta file not created for path with spaces" >&2; exit 1; }
grep -q "<sparkle:deltas>" "$OUT_DELTA/appcast.xml" || { echo "FAIL: missing <sparkle:deltas>" >&2; exit 1; }
grep -q 'sparkle:deltaFrom="202612010001"' "$OUT_DELTA/appcast.xml" || { echo "FAIL: missing deltaFrom attribute" >&2; exit 1; }
grep -q 'url="https://example.test/releases/v0.2.0/OpenBrowser-from-202612010001.delta"' "$OUT_DELTA/appcast.xml" || { echo "FAIL: wrong delta URL" >&2; exit 1; }
! grep -q 'sparkle:deltaFrom="202612050002"' "$OUT_DELTA/appcast.xml" || { echo "FAIL: self-delta should be skipped" >&2; exit 1; }

# Verify the generated delta actually applies cleanly to OLD_APP and reproduces NEW_APP's payload.
APPLIED="$DIR/Applied.app"
vendor/sparkle/bin/BinaryDelta apply "$OLD_APP" "$APPLIED" "$DELTA_FILE"
cmp -s "$NEW_APP/Contents/Resources/payload.txt" "$APPLIED/Contents/Resources/payload.txt" || { echo "FAIL: applied delta payload mismatch" >&2; exit 1; }
echo "ok: delta generated, signed, listed in appcast.xml, and applied cleanly (with spaces in path)"

# A different, valid signing key must never produce a release that cannot update.
/usr/libexec/PlistBuddy -c "Add :SUPublicEDKey string $(/usr/libexec/PlistBuddy -c 'Print SUPublicEDKey' resources/Sparkle.plist)" "$NEW_APP/Contents/Info.plist"
if OPENBROWSER_STABLE_VERSION=0.2.0 scripts/appcast.sh "$OUT_FULL/OpenBrowser.zip" "$NEW_APP" >"$DIR/mismatch" 2>&1; then
  echo "FAIL: accepted a different project signing key" >&2
  exit 1
fi
grep -q "does not match" "$DIR/mismatch"
echo "ok: rejected a signing key different from the app's"
