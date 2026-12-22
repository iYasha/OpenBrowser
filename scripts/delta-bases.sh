#!/bin/bash
# Print one verified OpenBrowser.app path per previous build, for one CPU. No base is required
# for a full update. Keep downloads and extracted apps outside the publish directory.
set -euo pipefail
cd "$(dirname "$0")/.."
DIR="$1"
SUFFIX="$2"
FEED="appcast$(echo "$SUFFIX" | tr '[:upper:]' '[:lower:]').xml"
ROOT=https://github.com/iYasha/openbrowser/releases
SIGN=vendor/sparkle/bin/sign_update

fetch_base() {
  local feed="$1" url sig version dest archive
  # A release's own item comes first. Never follow arbitrary URLs from the feed.
  url="$(xmllint --xpath 'string(/rss/channel/item[1]/enclosure/@url)' "$feed")" || return 1
  sig="$(xmllint --xpath 'string(/rss/channel/item[1]/enclosure/@*[local-name()="edSignature"])' "$feed")" || return 1
  local root="$ROOT"
  version="${url#"$root/download/v"}"
  version="${version%/*}"
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && [ "$url" = "$root/download/v$version/OpenBrowser$SUFFIX.zip" ] && [ -n "$sig" ] || return 1
  dest="$DIR/$version"
  [ "$version" != "$OPENBROWSER_VERSION" ] && [ ! -d "$dest/OpenBrowser.app" ] || return 0
  archive="$DIR/base.zip"
  curl -fsSL --retry 2 --max-time 180 -o "$archive" "$url" || return 1
  if [ -n "${SPARKLE_PRIVATE_KEY:-}" ]; then
    printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SIGN" --verify --ed-key-file - "$archive" "$sig" >&2 || return 1
  else
    "$SIGN" --verify --account openbrowser "$archive" "$sig" >&2 || return 1
  fi
  ditto -x -k "$archive" "$dest" || return 1
  [ "$(scripts/asset-suffix.sh "$dest/OpenBrowser.app" || echo invalid)" = "$SUFFIX" ] || return 1
  printf '%s\n' "$dest/OpenBrowser.app"
}

mkdir -p "$DIR"
if ! curl -fsSL --retry 2 --max-time 30 -o "$DIR/latest.xml" "$ROOT/latest/download/$FEED" ||
   ! fetch_base "$DIR/latest.xml"; then
  echo "Skipping delta from the previous New release ($FEED)" >&2
fi
if [ -n "${OPENBROWSER_STABLE_FEED:-}" ] && ! fetch_base "$OPENBROWSER_STABLE_FEED"; then
  echo "Skipping delta from Stable ($FEED)" >&2
fi
