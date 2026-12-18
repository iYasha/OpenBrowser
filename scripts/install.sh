#!/bin/bash
# Installs or updates OpenBrowser from the latest GitHub release.
#   curl -fsSL https://raw.githubusercontent.com/iYasha/openbrowser/main/scripts/install.sh | bash
# Files downloaded with curl carry no quarantine flag, so macOS opens the
# unnotarized build without the Gatekeeper prompt a browser download triggers.
# Overrides: OPENBROWSER_DOWNLOAD_URL (zip to install), OPENBROWSER_INSTALL_DIR, OPENBROWSER_NO_OPEN=1.
set -euo pipefail

say() { printf '\033[1m%s\033[0m\n' "$*"; }
fail() { printf '\033[31m%s\033[0m\n' "$*" >&2; exit 1; }

# Everything runs from main so a partially downloaded script never executes.
main() {
  [ "$(uname -s)" = Darwin ] || fail "OpenBrowser runs on macOS only."
  # hw.optional.arm64 is 1 on Apple silicon even when this shell runs under Rosetta.
  local asset=OpenBrowser-Intel.zip
  [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] && asset=OpenBrowser.zip
  local url="${OPENBROWSER_DOWNLOAD_URL:-https://github.com/iYasha/openbrowser/releases/latest/download/$asset}"
  local dir="${OPENBROWSER_INSTALL_DIR:-}"

  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || fail "OpenBrowser needs macOS 14 Sonoma or later."

  if [ -z "$dir" ]; then
    if [ -w /Applications ]; then dir=/Applications; else dir="$HOME/Applications"; fi
  fi
  mkdir -p "$dir"

  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT

  say "Downloading OpenBrowser…"
  curl -fL --progress-bar -o "$TMP/OpenBrowser.zip" "$url" || fail "The download failed. Check your connection and run the command again."
  ditto -x -k "$TMP/OpenBrowser.zip" "$TMP" || fail "The download was damaged. Run the command again."
  [ -d "$TMP/OpenBrowser.app" ] || fail "The download did not contain OpenBrowser.app."

  if pgrep -xq OpenBrowser; then
    say "Quitting OpenBrowser to update it…"
    osascript -e 'quit app "OpenBrowser"' >/dev/null 2>&1 || true
    for _ in $(seq 20); do pgrep -xq OpenBrowser || break; sleep 0.5; done
    pgrep -xq OpenBrowser && fail "OpenBrowser is still running. Quit it and run the command again."
  fi

  rm -rf "$dir/OpenBrowser.app"
  mv "$TMP/OpenBrowser.app" "$dir/"
  xattr -dr com.apple.quarantine "$dir/OpenBrowser.app" 2>/dev/null || true

  say "OpenBrowser is installed in $dir. Run this command again any time to update."
  [ -n "${OPENBROWSER_NO_OPEN:-}" ] || open "$dir/OpenBrowser.app"
}

main "$@"
