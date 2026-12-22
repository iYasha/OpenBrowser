#!/bin/bash
# Writes build/dist/appcast.xml and appcast-stable.xml, the Sparkle feeds installed copies of OpenBrowser check every
# 8 hours (SUFeedURL: releases/latest/download/appcast.xml). Intel copies read
# appcast-intel.xml (scripts/build.sh), written when the app is the Intel one. The update archive is
# signed with the EdDSA key: SPARKLE_PRIVATE_KEY (CI secret), or the "openbrowser" key in the
# login keychain (made once with vendor/sparkle/bin/generate_keys --account openbrowser).
#   scripts/appcast.sh [OpenBrowser.zip] [OpenBrowser.app] [release-notes.html]
# OPENBROWSER_UPDATE_URL overrides the download URL (tests point it at a local server).
# Channels (GitHub #476, docs/release.md): appcast$SUFFIX.xml also holds the Stable release and
# appcast-stable$SUFFIX.xml holds it alone (scripts/appcast-feeds.py). OPENBROWSER_STABLE_FEED is an appcast holding
# OpenBrowser $OPENBROWSER_STABLE_VERSION (scripts/release.sh fetches it); without one this release is Stable as well.
set -euo pipefail
cd "$(dirname "$0")/.."
ZIP="${1:-build/dist/OpenBrowser.zip}"
APP="${2:-build/OpenBrowser.app}"
NOTES="${3:-}"
SUFFIX="$(scripts/asset-suffix.sh "$APP")"
SUFFIX_LOWER="$(echo "$SUFFIX" | tr '[:upper:]' '[:lower:]')"
OUT_DIR="$(dirname "$ZIP")"
WORK="$(mktemp -d /tmp/openbrowser-appcast.XXXXXX)"
OUT="$WORK/appcast.xml"
trap 'rm -rf "$WORK"' EXIT

plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Contents/Info.plist"; }
VERSION="$(plist CFBundleShortVersionString)"
BUILD="$(plist CFBundleVersion)"
MIN_OS="$(plist LSMinimumSystemVersion)"
URL="${OPENBROWSER_UPDATE_URL:-https://github.com/iYasha/openbrowser/releases/download/v$VERSION/$(basename "$ZIP")}"

ENCLOSURE="$(scripts/sparkle-sign.sh "$ZIP")"
if [ "${OPENBROWSER_RELEASE:-}" = 1 ] || plist SUPublicEDKey >/dev/null 2>&1; then
  PUBLIC_KEY="$(plist SUPublicEDKey)"
  SIGNATURE="$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' <<< "$ENCLOSURE")"
  xcrun swift scripts/verify-update.swift "$PUBLIC_KEY" "$SIGNATURE" "$ZIP"
fi

# Optional Sparkle binary deltas (OPENBROWSER_DELTA_PREV_APPS: newline-separated paths to old .app bundles):
# cuts update downloads ~85-95% when OpenBrowser Framework.framework is unchanged.
DELTAS=""
if [ -n "${OPENBROWSER_DELTA_PREV_APPS:-}" ] && [ -x vendor/sparkle/bin/BinaryDelta ]; then
  BASE_URL="$(dirname "$URL")"
  DELTA_ENTRIES=""
  while IFS= read -r PREV_APP; do
    [ -n "$PREV_APP" ] && [ -d "$PREV_APP" ] || continue
    PREV_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$PREV_APP/Contents/Info.plist" 2>/dev/null || true)"
    [[ "$PREV_BUILD" =~ ^[0-9]+$ ]] && [ "$PREV_BUILD" != "$BUILD" ] || continue
    [ "$(scripts/asset-suffix.sh "$PREV_APP" || echo invalid)" = "$SUFFIX" ] || continue
    DELTA_NAME="OpenBrowser$SUFFIX-from-$PREV_BUILD.delta"
    DELTA_PATH="$OUT_DIR/$DELTA_NAME"
    [ ! -f "$WORK/$DELTA_NAME" ] || continue
    # BinaryDelta checks the reconstructed bundle's hash on apply. Publish only smaller, usable patches.
    PATCH="$WORK/$DELTA_NAME"
    if ! vendor/sparkle/bin/BinaryDelta create "$PREV_APP" "$APP" "$PATCH" >/dev/null ||
       [ "$(stat -f %z "$PATCH")" -ge "$(stat -f %z "$ZIP")" ] ||
       ! vendor/sparkle/bin/BinaryDelta apply "$PREV_APP" "$WORK/$PREV_BUILD.app" "$PATCH" >/dev/null; then
      echo "Skipping failed or oversized $DELTA_NAME" >&2
      continue
    fi
    cp "$PATCH" "$DELTA_PATH"
    DELTA_SIG="$(scripts/sparkle-sign.sh "$DELTA_PATH")"
    DELTA_ENTRIES="$DELTA_ENTRIES
        <enclosure url=\"$BASE_URL/$DELTA_NAME\" sparkle:deltaFrom=\"$PREV_BUILD\" type=\"application/octet-stream\" $DELTA_SIG/>"
  done <<< "$OPENBROWSER_DELTA_PREV_APPS"
  if [ -n "$DELTA_ENTRIES" ]; then
    DELTAS="
      <sparkle:deltas>$DELTA_ENTRIES
      </sparkle:deltas>"
  fi
fi

DESCRIPTION=""
if [ -n "$NOTES" ] && [ -f "$NOTES" ]; then
  DESCRIPTION="
      <description><![CDATA[$(cat "$NOTES")]]></description>"
fi

cat > "$OUT" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>OpenBrowser</title>
    <link>https://github.com/iYasha/openbrowser/releases</link>
    <item>
      <title>OpenBrowser $VERSION</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$MIN_OS</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://github.com/iYasha/openbrowser/releases</sparkle:fullReleaseNotesLink>$DESCRIPTION
      <enclosure url="$URL" type="application/octet-stream" $ENCLOSURE/>$DELTAS
    </item>
  </channel>
</rss>
XML
STABLE_FEED="${OPENBROWSER_STABLE_FEED:-$OUT}"
STABLE_VERSION="${OPENBROWSER_STABLE_VERSION:-$VERSION}"
[ -n "${OPENBROWSER_STABLE_FEED:-}" ] && [ -z "${OPENBROWSER_STABLE_VERSION:-}" ] && { echo "OPENBROWSER_STABLE_FEED needs OPENBROWSER_STABLE_VERSION" >&2; exit 1; }
if [ -n "${OPENBROWSER_STABLE_FEED:-}" ]; then
  scripts/sparkle-sign.sh --verify "$STABLE_FEED"
fi
python3 scripts/appcast-feeds.py "$OUT_DIR" "$SUFFIX_LOWER" "$OUT" "$VERSION" "$STABLE_FEED" "$STABLE_VERSION"
# Sparkle verifies the XML itself before accepting any of its contents.
for feed in "$OUT_DIR/appcast$SUFFIX_LOWER.xml" "$OUT_DIR/appcast-stable$SUFFIX_LOWER.xml"; do
  scripts/sparkle-sign.sh "$feed"
  scripts/sparkle-sign.sh --verify "$feed"
done
echo "Feeds for OpenBrowser $VERSION (build $BUILD), Stable OpenBrowser $STABLE_VERSION"
