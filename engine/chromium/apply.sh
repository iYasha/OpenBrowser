#!/bin/bash
# apply.sh <chromium src>: puts OpenBrowser's engine layer into a Chromium checkout. Idempotent.
#   - copies engine/chromium/openbrowser to <src>/openbrowser (built into Chrome's framework as //openbrowser:core)
#   - Chrome's hooks: chrome/browser/openbrowser_engine_hooks.h, ChromeBrowserMainParts::Create adds OpenBrowser's startup
#     part, ChromeBrowserMainPartsMac leaves OpenBrowser's NSApp delegate and menu alone, the framework exports OpenBrowserEngineMain and the bridge's classes (framework.exports and .order), chrome_dll depends on //openbrowser:core
#   - OpenBrowser's branding (branding/BRANDING, OpenBrowser's icon and product logo; the product strings say OpenBrowser: rebrand_strings.py)
#   - OpenBrowser's changes to Chrome's own code (patches/series)
#   - a stand-in Widevine signer (OpenBrowser plays DRM through WebKit, not Widevine)
# docs/chromium-engine.md says what the layer is for.
set -euo pipefail
SRC="$1"
HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$SRC/chrome/app/chrome_main.cc" ] || { echo "not a Chromium src: $SRC" >&2; exit 1; }

rsync -a --delete "$HERE/openbrowser/" "$SRC/openbrowser/"
# The bridge implements the app's header (Sources/OpenBrowserCEF/include/OpenBrowserCEF.h).
cp "$HERE/../../Sources/OpenBrowserCEF/include/OpenBrowserCEF.h" "$SRC/openbrowser/OpenBrowserCEF.h"
cp "$HERE/../../Sources/OpenBrowserCEF/OpenBrowserContentBlocker.h" "$SRC/openbrowser/OpenBrowserContentBlocker.h"
cp "$HERE/../../Sources/OpenBrowserCEF/OpenBrowserSafeBrowsingUpdate.h" "$SRC/openbrowser/OpenBrowserSafeBrowsingUpdate.h"
cp "$HERE/hooks/openbrowser_engine_hooks.h" "$SRC/chrome/browser/openbrowser_engine_hooks.h"
cp "$HERE/hooks/openbrowser_permission_hook.h" "$SRC/chrome/browser/openbrowser_permission_hook.h"
cp "$HERE/hooks/openbrowser_extension_install_hook.h" "$SRC/chrome/browser/openbrowser_extension_install_hook.h"
cp "$HERE/hooks/openbrowser_password_prompt_hook.h" "$SRC/chrome/browser/openbrowser_password_prompt_hook.h"
# OpenBrowser's name, bundle id and icon for Chrome's framework and helpers ("OpenBrowser Framework", "OpenBrowser Helper (Renderer)", and
# the Alerts helper macOS lists notifications under). Written only when different, so a rerun rebuilds nothing.
cmp -s "$HERE/branding/BRANDING" "$SRC/chrome/app/theme/chromium/BRANDING" ||
  cp "$HERE/branding/BRANDING" "$SRC/chrome/app/theme/chromium/BRANDING"
cmp -s "$HERE/../../resources/AppIcon.icns" "$SRC/chrome/app/theme/chromium/mac/app.icns" ||
  cp "$HERE/../../resources/AppIcon.icns" "$SRC/chrome/app/theme/chromium/mac/app.icns"
# Chromium's product logo (chrome://settings/help, chrome://theme/current-channel-logo: IDR_PRODUCT_LOGO_16/32 and the
# unscaled 16–256) is OpenBrowser's icon, rendered from resources/AppIcon.icns (#1768).
(cd "$HERE/branding/theme" && find . -name '*.png') | while read -r png; do
  cmp -s "$HERE/branding/theme/$png" "$SRC/chrome/app/theme/$png" ||
    cp "$HERE/branding/theme/$png" "$SRC/chrome/app/theme/$png"
done
# Google's Widevine signer isn't in public checkouts; an official build of Chrome's framework runs it.
if [ ! -f "$SRC/third_party/widevine/scripts/signature_generator.py" ]; then
  mkdir -p "$SRC/third_party/widevine/scripts"
  cp "$HERE/hooks/widevine_signature_generator.py" "$SRC/third_party/widevine/scripts/signature_generator.py"
fi

# OpenBrowser's changes to Chrome's own code (patches/series) and its startup hooks, each file rebuilt from Chrome's own copy
# and written only when it comes out different (apply-patches.py).
python3 -I "$HERE/apply-patches.py" "$SRC"

# Chrome code that CHECKs it found a UI element crashes OpenBrowser, whose pages belong to a hidden Browser
# (crash-clear-browsing-data-cancel): a new Chrome that adds one stops here until it gets a patch.
python3 "$HERE/check-element-checks.py" "$SRC" || exit 1
