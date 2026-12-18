#!/bin/bash
# Build (if needed) and launch OpenBrowser. Pass --rebuild to force a build.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ "${1:-}" = "--rebuild" ] || [ ! -d build/OpenBrowser.app ]; then scripts/build.sh "${2:-release}"; fi
source scripts/local-env.sh
env -u ELECTRON_RUN_AS_NODE open -n build/OpenBrowser.app --args "${@:3}"
