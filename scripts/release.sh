#!/bin/bash
# Full distributable build: build, sign, notarize, package, notarize the DMG, and
# write the Sparkle appcast for the update archive, once per CPU.
#   OPENBROWSER_VERSION=0.1.0 OPENBROWSER_SIGN_IDENTITY="Developer ID Application: …" scripts/release.sh
# Every release ships Apple silicon (OpenBrowser.dmg, OpenBrowser.zip, appcast.xml, appcast-stable.xml) and Intel
# (OpenBrowser-Intel.dmg, OpenBrowser-Intel.zip, appcast-intel.xml, appcast-stable-intel.xml). OPENBROWSER_ARCHS="arm64" (or "x86_64")
# builds one; the Release workflow runs one per job and merges them.
# Without OPENBROWSER_SIGN_IDENTITY it still produces an ad-hoc build and packages, so
# the pipeline can be exercised before certificates exist. The appcast needs the
# update signing key (SPARKLE_PRIVATE_KEY, or the "openbrowser" key in the login keychain).
set -euo pipefail
cd "$(dirname "$0")/.."
export OPENBROWSER_VERSION="${OPENBROWSER_VERSION:-0.1.0}"
# One build number for both CPUs.
export OPENBROWSER_BUILD="${OPENBROWSER_BUILD:-$(date +%Y%m%d%H%M)}"
# Release builds carry the update feed (scripts/build.sh drops it otherwise).
export OPENBROWSER_RELEASE=1
IDENTITY="${OPENBROWSER_SIGN_IDENTITY:--}"
ARCHS="${OPENBROWSER_ARCHS:-arm64 x86_64}"

# Local packaging is opt-in. Never pick up an unrelated key from the shell.
if [ "${OPENBROWSER_BUNDLE_PROJECT_KEY:-}" = 1 ]; then
  unset GOOGLE_API_KEY
  source scripts/local-env.sh
  export OPENBROWSER_GOOGLE_API_KEY="${GOOGLE_API_KEY:?Missing GOOGLE_API_KEY in .env.local}"
  unset GOOGLE_API_KEY
  echo "Including the readable project Safe Browsing key in the release."
fi

# A release ships an engine with every security fix Chrome stable has shipped: Chromium fixes security bugs only in
# its newest builds. OPENBROWSER_ALLOW_OLD_ENGINE=1 ships the pinned one anyway (an urgent fix while the new engine
# is still building); say so in the release notes.
if [ "${OPENBROWSER_ALLOW_OLD_ENGINE:-}" != 1 ]; then
  scripts/check-engine-update.sh --check ||
    { echo "Release stopped: the engine lacks Chrome stable's security fixes (OPENBROWSER_ALLOW_OLD_ENGINE=1 to ship it anyway)" >&2; exit 1; }
fi

# The Stable channel's release (GitHub #476, docs/release.md "Channels"): scripts/promote.sh sets it. Its own
# appcast holds its signed item, which goes into this release's feeds next to the new one.
export OPENBROWSER_STABLE_VERSION="${OPENBROWSER_STABLE_VERSION:-$(tr -d '[:space:]' < scripts/stable-version)}"
STABLE_DIR="$(mktemp -d /tmp/openbrowser-stable.XXXXXX)"
trap 'rm -rf "$STABLE_DIR"' EXIT

# OPENBROWSER_RESUME=<dir> (the Release workflow's rerun, or by hand): a CPU whose signed app, DMG and
# Apple submission id are in <dir> (scripts/keep-pending.sh wrote them when a run stopped while
# Apple was still checking) is not built again: its notarization is picked up where it was.
RESUME="${OPENBROWSER_RESUME:-}"
[ -n "$RESUME" ] || rm -rf build/dist
mkdir -p build/dist
for ARCH in $ARCHS; do
  # build.sh's rule: the host CPU builds build/OpenBrowser.app, the other one build/<arch>/OpenBrowser.app.
  if [ "$ARCH" = "$(uname -m)" ]; then APP="build/OpenBrowser.app"; else APP="build/$ARCH/OpenBrowser.app"; fi
  if [ -n "$RESUME" ] && [ -f "$RESUME/$ARCH/OpenBrowser.app.zip" ] && ls "$RESUME/$ARCH"/*.dmg.submission >/dev/null 2>&1; then
    echo "Resuming $ARCH from $RESUME/$ARCH (submission $(cat "$RESUME/$ARCH"/*.dmg.submission))"
    rm -rf "$APP" && mkdir -p "$(dirname "$APP")"
    ditto -x -k "$RESUME/$ARCH/OpenBrowser.app.zip" "$(dirname "$APP")"
    cp "$RESUME/$ARCH"/*.dmg "$RESUME/$ARCH"/*.dmg.submission build/dist/
    scripts/fetch-sparkle.sh   # build.sh fetches it; the appcast below signs with it
    SUFFIX="$(scripts/asset-suffix.sh "$APP")"
  else
    OPENBROWSER_ARCH="$ARCH" scripts/build.sh release
    # A signed release claims Touch ID and iCloud Keychain passkeys and iCloud sync, as its profile grants, before
    # Apple sees it. OPENBROWSER_SKIP_ENTITLEMENTS="<why>" releases without them; say why in the notes.
    if [ "$IDENTITY" != "-" ] && [ -z "${OPENBROWSER_SKIP_ENTITLEMENTS:-}" ]; then
      scripts/check-entitlements.sh "$APP" ||
        { echo "Release stopped (OPENBROWSER_SKIP_ENTITLEMENTS=\"<why>\" to release anyway)" >&2; exit 1; }
    fi
    SUFFIX="$(scripts/asset-suffix.sh "$APP")"
    rm -f "build/dist/OpenBrowser$SUFFIX.dmg.submission"
    # The DMG holds the app as signed; its notarization covers both, and notarize-dist.sh packs it again stapled.
    scripts/package.sh "$APP"
  fi

  # The web features (docs/web-features.md): file pickers, print, dialogs, prompts and choosers on this build, in
  # the background while Apple notarizes it. 0.1.49 shipped with every upload button dead (#571) and print preview
  # 3 pt tall (#574) because nothing tried them. On a copy (stapling writes into the app), for this Mac's CPU
  # (the other CPU's app is the same code). OPENBROWSER_SKIP_WEB_FEATURES="<why>" releases without it; say why in the notes.
  # Then the snapshots (scripts/scenario.sh snapshots): every scenario's snapshots against Tests/Snapshots on a 2x
  # screen, one at a time, on the same copy. Two broke on main unseen when a PR gave a fixture its icons (22 Nov
  # 2026): nothing ran them. OPENBROWSER_SKIP_SNAPSHOTS="<why>" releases without them.
  WEB_FEATURES_PID=""
  if [ "$ARCH" = "$(uname -m)" ] && { [ -z "${OPENBROWSER_SKIP_WEB_FEATURES:-}" ] || [ -z "${OPENBROWSER_SKIP_SNAPSHOTS:-}" ]; }; then
    rm -rf build/web-features && mkdir -p build/web-features
    ditto "$APP" build/web-features/OpenBrowser.app
    (
      # Each writes 0 or 1 (set -e would end the subshell on the first failure, before the snapshots ran).
      if [ -z "${OPENBROWSER_SKIP_WEB_FEATURES:-}" ]; then
        if OPENBROWSER_APP="$PWD/build/web-features/OpenBrowser.app" OPENBROWSER_BUDGETS=report scripts/scenario.sh web-features \
          > build/web-features/run.log 2>&1; then echo 0; else echo 1; fi > build/web-features/web-features.status
      fi
      if [ -z "${OPENBROWSER_SKIP_SNAPSHOTS:-}" ]; then
        if OPENBROWSER_APP="$PWD/build/web-features/OpenBrowser.app" scripts/scenario.sh snapshots \
          > build/web-features/snapshots.log 2>&1; then echo 0; else echo 1; fi > build/web-features/snapshots.status
      fi
    ) &
    WEB_FEATURES_PID=$!
  fi
  [ -z "${OPENBROWSER_SKIP_WEB_FEATURES:-}" ] || echo "web features skipped: $OPENBROWSER_SKIP_WEB_FEATURES" | tee "build/dist/web-features-$ARCH.txt"
  [ -z "${OPENBROWSER_SKIP_SNAPSHOTS:-}" ] || echo "snapshots skipped: $OPENBROWSER_SKIP_SNAPSHOTS" | tee "build/dist/snapshots-$ARCH.txt"

  if [ "$IDENTITY" != "-" ]; then
    # Two submissions per CPU (notarize-dist.sh): the DMG as packaged, whose ticket goes on the app, then the DMG
    # packed again with that stapled app. An install from the DMG then carries its ticket offline (GitHub #720).
    scripts/notarize-dist.sh "$APP" "build/dist/OpenBrowser$SUFFIX.dmg"
    # The DMG and the app inside it both carry their tickets, or the release stops.
    MNT="$(mktemp -d)"
    hdiutil attach -nobrowse -readonly -mountpoint "$MNT" "build/dist/OpenBrowser$SUFFIX.dmg" > /dev/null
    if xcrun stapler validate -q "$MNT/OpenBrowser.app"; then IN_DMG=stapled; else IN_DMG=missing; fi
    hdiutil detach -quiet "$MNT" || true
    [ "$IN_DMG" = stapled ] || { echo "Release stopped: OpenBrowser.app in OpenBrowser$SUFFIX.dmg has no notarization ticket" >&2; exit 1; }
    xcrun stapler validate -q "build/dist/OpenBrowser$SUFFIX.dmg" ||
      { echo "Release stopped: OpenBrowser$SUFFIX.dmg has no notarization ticket" >&2; exit 1; }
    # Zip the stapled app: Sparkle updates and scripts/install.sh carry the ticket offline.
    ditto -c -k --keepParent "$APP" "build/dist/OpenBrowser$SUFFIX.zip"
    # On its own line so set -e fails the release when Gatekeeper rejects the app.
    spctl --assess --type execute --verbose=2 "$APP"
    echo "Gatekeeper accepts $APP"
  else
    echo "Ad-hoc build: not notarized. Set OPENBROWSER_SIGN_IDENTITY and notary credentials for a distributable build." >&2
  fi
  if [ -n "$WEB_FEATURES_PID" ]; then
    echo "Waiting for the web features and snapshots on $ARCH (build/web-features/run.log, snapshots.log)"
    wait "$WEB_FEATURES_PID" || true
    # Never left registered next to the installed OpenBrowser.
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
      -u build/web-features/OpenBrowser.app 2>/dev/null || true
    rm -rf build/web-features/OpenBrowser.app
    if [ -z "${OPENBROWSER_SKIP_WEB_FEATURES:-}" ]; then
      cp build/scenarios/web-features.txt "build/dist/web-features-$ARCH.txt"
      cat "build/dist/web-features-$ARCH.txt"
      if [ "$(cat build/web-features/web-features.status 2>/dev/null)" != 0 ]; then
        tail -40 build/web-features/run.log >&2
        echo "Release stopped: a web feature is broken on this build (docs/web-features.md)." >&2
        echo "Fix it, or OPENBROWSER_SKIP_WEB_FEATURES=\"<why>\" to release anyway and say so in the notes." >&2
        exit 1
      fi
    fi
    if [ -z "${OPENBROWSER_SKIP_SNAPSHOTS:-}" ]; then
      cp build/scenarios/snapshots.txt "build/dist/snapshots-$ARCH.txt" 2>/dev/null || true
      cat build/web-features/snapshots.log
      if [ "$(cat build/web-features/snapshots.status 2>/dev/null)" != 0 ]; then
        echo "Release stopped: a snapshot differs from Tests/Snapshots on this build (build/scenarios/<name>/snapshots/*.diff.png)." >&2
        echo "Fix it, re-record an intended change (OPENBROWSER_SNAPSHOT_RECORD=1 scripts/scenario.sh <name>, on a Retina screen)," >&2
        echo "or OPENBROWSER_SKIP_SNAPSHOTS=\"<why>\" to release anyway and say so in the notes." >&2
        exit 1
      fi
    fi
  fi
  SUFFIX_LOWER="$(echo "$SUFFIX" | tr '[:upper:]' '[:lower:]')"
  export OPENBROWSER_STABLE_FEED="$STABLE_DIR/appcast$SUFFIX_LOWER.xml"
  if [ "$OPENBROWSER_STABLE_VERSION" != "$OPENBROWSER_VERSION" ]; then
    curl -fsSL -o "$OPENBROWSER_STABLE_FEED" \
      "https://github.com/iYasha/openbrowser/releases/download/v$OPENBROWSER_STABLE_VERSION/appcast$SUFFIX_LOWER.xml"
  else
    unset OPENBROWSER_STABLE_FEED  # this release is Stable itself
  fi
  python3 Tests/check-openbrowser.py --release "$APP"
  # Installed copies update from the zip; the appcast must sign the final one.
  # A resumed run may have patches left from an earlier attempt.
  rm -f "build/dist/OpenBrowser$SUFFIX-from-"*.delta
  BASES="${OPENBROWSER_DELTA_PREV_APPS:-}"
  if [ -z "$BASES" ] && [ "${OPENBROWSER_DELTAS:-1}" = 1 ]; then
    BASES="$(scripts/delta-bases.sh "$STABLE_DIR/$ARCH" "$SUFFIX")"
  fi
  OPENBROWSER_DELTA_PREV_APPS="$BASES" scripts/appcast.sh "build/dist/OpenBrowser$SUFFIX.zip" "$APP" "${OPENBROWSER_RELEASE_NOTES:-}"
done
(cd build/dist && shopt -s nullglob && shasum -a 256 OpenBrowser*.zip OpenBrowser*.dmg OpenBrowser*.delta > SHA256SUMS.txt)
echo "Release artifacts in build/dist:"
ls -la build/dist
