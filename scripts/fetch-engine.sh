#!/bin/bash
# Downloads the pinned engine (Chrome's framework with OpenBrowser's layer and patches, built by
# scripts/build-chromium.sh and published by scripts/publish-engine.sh) into vendor/engine
# (ENGINE_DIR overrides; scripts/build.sh puts the other CPU's in vendor/engine-<arch>). Safe to re-run;
# skips what is already there. docs/chromium-engine.md says what the engine is.
set -euo pipefail
cd "$(dirname "$0")/.."

ENGINE_VERSION="${ENGINE_VERSION:-159.0.8154.113}"
# Bump the suffix when the build changes but the Chrome version does not.
ENGINE_RELEASE="${ENGINE_RELEASE:-engine-${ENGINE_VERSION}-13}"
CPU="${ENGINE_CPU:-$([ "$(uname -m)" = arm64 ] && echo arm64 || echo x64)}"
DIR="${ENGINE_DIR:-vendor/engine}"
URL="${ENGINE_URL:-https://github.com/VictorKildahl/cra/releases/download/${ENGINE_RELEASE}/cra_framework_${CPU}.tar.xz}"

if { [ -d "$DIR/OpenBrowser Framework.framework" ] || [ -d "$DIR/Cra Framework.framework" ]; } && [ "$(cat "$DIR/.cra-source" 2>/dev/null)" = "$URL" ]; then
  exit 0
fi
echo "Downloading the engine ${ENGINE_RELEASE} (${CPU})..."
rm -rf "$DIR-download"
mkdir -p "$DIR-download"
python3 scripts/download-release.py "$URL" "$DIR-download/engine.tar.xz"
tar -xJf "$DIR-download/engine.tar.xz" -C "$DIR-download"
name="OpenBrowser Framework.framework"
if [ ! -d "$DIR-download/$name" ]; then name="Cra Framework.framework"; fi
[ -d "$DIR-download/$name" ] || { echo "No Cra Framework.framework in $URL" >&2; exit 1; }
rm -rf "$DIR"
mkdir -p "$DIR"
mv "$DIR-download/$name" "$DIR/"
rm -rf "$DIR-download"
echo "$URL" > "$DIR/.cra-source"
