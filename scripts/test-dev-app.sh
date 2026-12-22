#!/bin/bash
# scripts/dev.sh puts OpenBrowserDev.app together on made-up binaries, engine and Sparkle (OPENBROWSER_DEV_BIN, --bundle), in a copy of
# the repo's layout: it takes the framework's own helpers and builds no OpenBrowserDev Helper apps (it copied a OpenBrowserHelper the
# engine build doesn't make, and failed). A second run keeps the bundle; another engine rebuilds it.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
# Build the fixtures with the selected Xcode, even when Command Line Tools is newer.
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
fail() { echo "dev app: $*" >&2; exit 1; }
if ps -axo comm= | awk -F/ '$NF == "OpenBrowserDev" { found = 1 } END { exit !found }'; then
  echo "Dev app: skipped (an OpenBrowserDev is running, and dev.sh won't build while one is)"; exit 0
fi
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
PB=/usr/libexec/PlistBuddy

mkdir -p "$T/scripts" "$T/resources" "$T/bin"
for notice in LICENSE brand/arc-icons/LICENSE engine/chromium/patches/ungoogled/LICENSE; do
  mkdir -p "$T/$(dirname "$notice")"
  cp "$notice" "$T/$notice"
done
cp scripts/brand-engine.py scripts/local-env.sh scripts/dev.sh scripts/app-identity.sh scripts/helper-entitlements.sh "$T/scripts/"
# This fixture must never use the developer's own signing identity or API key.
unset OPENBROWSER_DEV_SIGN_IDENTITY
(
  cd "$T"
  unset GOOGLE_API_KEY UNRELATED_SETTING
  source scripts/local-env.sh
  [ -z "${GOOGLE_API_KEY+x}" ] || fail "a missing file added a key"
  printf '%s\n' 'UNRELATED_SETTING=test' 'touch env-executed' > .env.local
  printf '%s' 'GOOGLE_API_KEY=local_test-key' >> .env.local
  source scripts/local-env.sh
  [ ! -e env-executed ] && [ -z "${UNRELATED_SETTING+x}" ] || fail "local settings ran as shell code"
  [ "${GOOGLE_API_KEY:-}" = local_test-key ] || fail "missing local key at launch"
  export GOOGLE_API_KEY=override
  source scripts/local-env.sh
  [ "$GOOGLE_API_KEY" = override ] || fail "local file replaced an explicit key"
)
mkdir -p "$T/engine/chromium/branding/theme/chromium"
cp engine/chromium/branding/theme/chromium/*.png "$T/engine/chromium/branding/theme/chromium/"
cp resources/AppIcon.icns "$T/resources/"
for f in Info.plist DockTile-Info.plist OpenBrowser.entitlements OpenBrowserHelperJIT.entitlements OpenBrowserHelperPlugin.entitlements; do
  cp "resources/$f" "$T/resources/$f"
done
mkdir -p "$T/resources/l10n/ru.lproj" && echo '"Close Tab" = "Закрыть вкладку";' > "$T/resources/l10n/ru.lproj/Localizable.strings"
echo 'int main(void) { return 0; }' > "$T/main.c"
echo 'int openbrowser_test(void) { return 0; }' > "$T/lib.c"
exe() { mkdir -p "$(dirname "$1")"; cc "$T/main.c" -o "$1"; }
# Signing rewrites a binary, so the built ones are told apart by a string they carry.
marked() { mkdir -p "$(dirname "$1")"; echo "const char *mark = \"$2\"; int main(void) { return mark[0] == 0; }" > "$T/m.c"; cc "$T/m.c" -o "$1"; }
carries() { grep -q "$2" "$1"; }
dylib() { mkdir -p "$(dirname "$1")"; cc -dynamiclib "$T/lib.c" -o "$1"; }
plist() {  # plist <file> <executable> <id> <package type>
  mkdir -p "$(dirname "$1")"
  $PB -c "Add :CFBundleExecutable string $2" -c "Add :CFBundleIdentifier string $3" \
      -c "Add :CFBundlePackageType string $4" "$1" >/dev/null
}
# A versioned framework, as Chrome's and Sparkle's are: Versions/<v> and symlinks to it.
versioned() {  # versioned <framework dir> <version> <name>
  local fw="$1" v="$2" name="$3"
  dylib "$fw/Versions/$v/$name"
  plist "$fw/Versions/$v/Resources/Info.plist" "$name" "test.$v" FMWK
  ln -s "$v" "$fw/Versions/Current"
  ln -s "Versions/Current/$name" "$fw/$name"
  ln -s Versions/Current/Resources "$fw/Resources"
}

marked "$T/bin/OpenBrowser" built-openbrowser-main; exe "$T/bin/OpenBrowserPluginHost"; dylib "$T/bin/libOpenBrowserDockTile.dylib"

SP="$T/vendor/sparkle/Sparkle.framework"
versioned "$SP" B Sparkle
exe "$SP/Versions/B/Autoupdate"
exe "$SP/Versions/B/Updater.app/Contents/MacOS/Updater"
plist "$SP/Versions/B/Updater.app/Contents/Info.plist" Updater test.updater APPL
echo 2.9.0 > "$T/vendor/sparkle/VERSION"

# Chrome's framework with OpenBrowser's layer: its helpers (one with Chromium's catalog icon) and tools inside it.
ENG="$T/vendor/engine"
FW="$ENG/Cra Framework.framework"
echo '__attribute__((used)) static const char service[] = "Cra Safe Storage";' >> "$T/lib.c"
versioned "$FW" 159.0.1 "Cra Framework"
dylib "$FW/Versions/159.0.1/Libraries/libEGL.dylib"
ln -s Versions/Current/Libraries "$FW/Libraries"
H="$FW/Versions/159.0.1/Helpers/Cra Helper (Renderer).app"
exe "$H/Contents/MacOS/Cra Helper (Renderer)"
plist "$H/Contents/Info.plist" "Cra Helper (Renderer)" test.helper APPL
$PB -c "Add :CFBundleIconName string app" "$H/Contents/Info.plist"
mkdir -p "$H/Contents/Resources" && echo catalog > "$H/Contents/Resources/Assets.car"
A="$FW/Versions/159.0.1/Helpers/Cra Helper (Alerts).app/Contents"
exe "$A/MacOS/Cra Helper (Alerts)"
plist "$A/Info.plist" "Cra Helper (Alerts)" dk.kildahl.cra.framework.AlertNotificationService APPL
$PB -c 'Add :CFBundleName string Cra Helper (Alerts)' "$A/Info.plist"
mkdir -p "$A/Resources/base.lproj"
strings="Resources/base.lproj/InfoPlist.strings"
plutil -create binary1 "$A/$strings"
plutil -insert CFBundleDisplayName -string Cra "$A/$strings"
exe "$FW/Versions/159.0.1/Helpers/chrome_crashpad_handler"
echo "https://example.invalid/engine-1" > "$ENG/.cra-source"

APP="$T/build/OpenBrowserDev.app"
# Two minutes at most: a dev.sh that can't build waits for a save instead of failing.
dev() {
  env OPENBROWSER_DEV_BIN="$T/bin" OPENBROWSER_ENGINE_FRAMEWORKS="$ENG" \
    perl -e 'alarm 120; exec @ARGV' "$T/scripts/dev.sh" "${1:---bundle}" 2>&1
}

out="$(dev)" || fail "the engine build failed: $out"
[ "$($PB -c 'Print :CFBundleExecutable' "$APP/Contents/Info.plist")" = OpenBrowserDev ] || fail "the executable isn't OpenBrowserDev"
[ "$($PB -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")" = io.github.iyasha.openbrowser.dev ] || fail "the bundle id isn't OpenBrowserDev's"
$PB -c 'Print :CFBundleURLTypes' "$APP/Contents/Info.plist" >/dev/null 2>&1 && fail "OpenBrowserDev claims openbrowser:// or http links"
$PB -c 'Print :SUFeedURL' "$APP/Contents/Info.plist" >/dev/null 2>&1 && fail "OpenBrowserDev has an update feed"
if grep -qF local_test-key "$APP/Contents/Info.plist"; then fail "local key embedded in the dev app"; fi
cmp LICENSE "$APP/Contents/Resources/licenses/Upstream-MIT.txt" || fail "upstream license missing"
carries "$APP/Contents/MacOS/OpenBrowserDev" built-openbrowser-main || fail "MacOS/OpenBrowserDev isn't the built OpenBrowser"
[ -f "$APP/Contents/MacOS/OpenBrowserPluginHost" ] || fail "no OpenBrowserPluginHost"
[ -f "$APP/Contents/PlugIns/OpenBrowserDockTile.docktileplugin/Contents/MacOS/OpenBrowserDockTile" ] || fail "no Dock tile plug-in"
[ -f "$APP/Contents/Frameworks/Cra Framework.framework/Cra Framework" ] || fail "no engine framework"
ls "$APP/Contents/Frameworks" | grep -q 'Helper' && fail "the engine build made helper apps of its own: $(ls "$APP/Contents/Frameworks")"
AH="$APP/Contents/Frameworks/Cra Framework.framework/Versions/Current/Helpers/Cra Helper (Renderer).app"
[ -e "$AH/Contents/Resources/Assets.car" ] && fail "the engine's helper keeps Chromium's catalog icon"
$PB -c 'Print :CFBundleIconName' "$AH/Contents/Info.plist" >/dev/null 2>&1 && fail "the engine's helper still names a catalog icon"
alert="$APP/Contents/Frameworks/Cra Framework.framework/Versions/Current/Helpers/Cra Helper (Alerts).app/Contents"
[ "$($PB -c 'Print :CFBundleIdentifier' "$alert/Info.plist")" = io.github.iyasha.openbrowser.dev.framework.AlertNotificationService ] ||
  fail "incorrect development notification identifier"
[ "$(plutil -extract CFBundleDisplayName raw -o - "$alert/$strings")" = OpenBrowserDev ] ||
  fail "wrong localized notification name"
[ "$(plutil -extract CFBundleDisplayName raw -o - "$A/$strings")" = Cra ] ||
  fail "modified the vendor notification helper"
codesign --verify --deep --strict "$APP" 2>&1 || fail "the bundle's signature doesn't verify"
cmp -s "$ENG/.cra-source" "$APP/Contents/Resources/engine-source" || fail "the bundle doesn't record its engine"
offset="$APP/Contents/Resources/StorageServiceOffset.txt"
[ -s "$offset" ] || fail "missing engine Keychain service offset"
python3 - "$APP/Contents/Frameworks/Cra Framework.framework/Cra Framework" "$offset" <<'PY'
from pathlib import Path
import sys

binary, offset = map(Path, sys.argv[1:])
assert offset.read_text().strip() == str(binary.read_bytes().index(b"OpenBrowser Test\0"))
PY

# Again with nothing changed: the bundle stays; with another engine it is made again.
out="$(dev)" || fail "the second build failed: $out"
grep -q '^Creating ' <<<"$out" && fail "an unchanged engine was copied again"
mv "$offset" "$T/old-offset"
out="$(dev)" || fail "the build without an offset failed: $out"
cmp -s "$T/old-offset" "$offset" || fail "a legacy bundle didn't get its offset"
# A Dock tile Info.plist edit reaches the bundle though the plug-in's binary didn't change, and it stays signed.
DOCK="$APP/Contents/PlugIns/OpenBrowserDockTile.docktileplugin"
$PB -c "Add :OpenBrowserTestEdit string dock-edit" "$T/resources/DockTile-Info.plist"
out="$(dev)" || fail "the build after a Dock tile plist edit failed: $out"
[ "$($PB -c 'Print :OpenBrowserTestEdit' "$DOCK/Contents/Info.plist" 2>/dev/null)" = dock-edit ] ||
  fail "an edit to DockTile-Info.plist didn't reach the bundle"
codesign --verify --strict "$DOCK" 2>&1 || fail "the Dock tile plug-in's signature doesn't verify after its plist changed"
echo "https://example.invalid/engine-2" > "$ENG/.cra-source"
out="$(dev)" || fail "the build on a new engine failed: $out"
grep -q '^Creating ' <<<"$out" || fail "a new engine wasn't copied"

# Intercept the selected certificate before codesign can look it up. A signing
# failure must stop the build, since an ad hoc retry would lose Keychain access.
export TEST_IDENTITY=0123456789ABCDEF0123456789ABCDEF01234567
printf '\nOPENBROWSER_DEV_SIGN_IDENTITY=%s\n' "$TEST_IDENTITY" >> "$T/.env.local"
cat > "$T/bin/codesign" <<'SH'
#!/bin/bash
case " $* " in
  *" --sign $TEST_IDENTITY "*) echo "test identity requested for ${!#}"; exit 1 ;;
esac
exec /usr/bin/codesign "$@"
SH
chmod +x "$T/bin/codesign"
export PATH="$T/bin:$PATH"
if out="$(dev --once)"; then fail "ignored the local dev signing identity or retried ad hoc"; fi
grep -Fxq "test identity requested for $APP" <<<"$out" || fail "wrong dev signing target: $out"
out="$(OPENBROWSER_DEV_SIGN_IDENTITY=- dev --once)" || fail "explicit ad hoc override failed: $out"
codesign --verify --deep --strict "$APP" || fail "invalid ad hoc bundle after override"
[ ! -e "$T/env-executed" ] || fail "signing settings ran as shell code"

echo "Dev app: OpenBrowserDev on the engine with its own helpers (none of OpenBrowser's), kept when unchanged, its Dock tile plist refreshed, remade for a new engine"
