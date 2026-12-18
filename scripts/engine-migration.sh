#!/bin/bash
# An OpenBrowser on CEF's data folder opens on the engine (docs/chromium-engine.md, step 4): a site's cookie and a tab's
# back and forward list carry over. CEF_APP is an OpenBrowser release on CEF (0.1.43 or older), ENGINE_APP a release build of this checkout:
#   CEF_APP=<OpenBrowser on CEF>.app ENGINE_APP=<OpenBrowser on the engine>.app scripts/engine-migration.sh
set -uo pipefail
cd "$(dirname "$0")/.."
: "${CEF_APP:?CEF_APP=<an OpenBrowser.app on CEF>}" "${ENGINE_APP:=$PWD/build/OpenBrowser.app}"
DATA="$(mktemp -d /tmp/openbrowser-migration.XXXXXX)"
trap 'rm -rf "$DATA"' EXIT
OPENBROWSER_APP="$CEF_APP" OPENBROWSER_SCENARIO_DATA="$DATA" scripts/scenario.sh Migration/cef-write || exit 1
OPENBROWSER_APP="$ENGINE_APP" OPENBROWSER_SCENARIO_DATA="$DATA" scripts/scenario.sh Migration/engine-read || exit 1
echo "Engine migration: passed"
