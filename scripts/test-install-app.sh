#!/bin/bash
# scripts/install-app.sh (build.sh's OPENBROWSER_INSTALL_DIR): a first copy, a second over it that keeps the folder and drops
# what the new build no longer has, and a folder that already holds the app (OPENBROWSER_INSTALL_DIR=build, also through a
# symlink), which used to delete the app it copied from (PR #1264).
set -euo pipefail
cd "$(dirname "$0")/.."
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fail() { echo "Install app: $*" >&2; exit 1; }
mkdir -p "$T/build/OpenBrowser.app/Contents/MacOS"
echo one > "$T/build/OpenBrowser.app/Contents/MacOS/OpenBrowser"
echo old > "$T/build/OpenBrowser.app/Contents/stale"

scripts/install-app.sh "$T/build/OpenBrowser.app" "$T/Apps"
[ "$(cat "$T/Apps/OpenBrowser.app/Contents/MacOS/OpenBrowser")" = one ] || fail "the first copy didn't get the app"
inode="$(stat -f %i "$T/Apps/OpenBrowser.app")"

echo two > "$T/build/OpenBrowser.app/Contents/MacOS/OpenBrowser"
rm "$T/build/OpenBrowser.app/Contents/stale"
scripts/install-app.sh "$T/build/OpenBrowser.app" "$T/Apps"
[ "$(cat "$T/Apps/OpenBrowser.app/Contents/MacOS/OpenBrowser")" = two ] || fail "a second copy didn't get the new build"
[ ! -e "$T/Apps/OpenBrowser.app/Contents/stale" ] || fail "a file the new build doesn't have stayed in the copy"
[ "$(stat -f %i "$T/Apps/OpenBrowser.app")" = "$inode" ] || fail "the copy's folder was replaced, not kept"

scripts/install-app.sh "$T/build/OpenBrowser.app" "$T/build" || fail "installing into the app's own folder failed"
[ "$(cat "$T/build/OpenBrowser.app/Contents/MacOS/OpenBrowser" 2>/dev/null)" = two ] || fail "installing into the app's own folder deleted it"
ln -s "$T/build" "$T/link"
scripts/install-app.sh "$T/build/OpenBrowser.app" "$T/link" || fail "installing through a symlink to the app's folder failed"
[ "$(cat "$T/build/OpenBrowser.app/Contents/MacOS/OpenBrowser" 2>/dev/null)" = two ] || fail "installing through a symlink to the app's folder deleted it"
echo "Install app: copied, copied again in place, and left alone in its own folder (also through a symlink)"
