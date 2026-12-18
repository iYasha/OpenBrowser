# Sourced at the repository root by the macOS bundle builders.
APP_NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' resources/Info.plist)"
APP_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' resources/Info.plist)"

engine_name() {
  if [ -d "$1/OpenBrowser Framework.framework" ]; then
    echo "OpenBrowser Framework"
  else
    echo "Cra Framework"
  fi
}

# The prebuilt Chromium framework locates the helpers by executable and directory
# name. Change only the identifiers and display names of the copies we sign.
brand_helper() {
  local plist="$1" prefix="$2" id name
  id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")" || return 1
  case "$id" in
    "$prefix".*) ;;  # Versions/Current may point to a helper already branded.
    io.github.iyasha.openbrowser.*) id="$prefix.${id#io.github.iyasha.openbrowser.}" ;;
    dk.kildahl.cra.*) id="$prefix.${id#dk.kildahl.cra.}" ;;
    *) return 0 ;;
  esac
  name="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' "$plist")" || return 1
  name="${name/#Cra/$APP_NAME}"
  plutil -replace CFBundleIdentifier -string "$id" "$plist" &&
    plutil -replace CFBundleName -string "$name" "$plist" &&
    plutil -replace CFBundleDisplayName -string "$name" "$plist"
}

# Distribute the original notices alongside the renamed app, even in local builds.
copy_app_notices() {
  local destination="$1/Contents/Resources/licenses"
  mkdir -p "$destination" &&
    cp LICENSE "$destination/Upstream-MIT.txt" &&
    cp brand/arc-icons/LICENSE "$destination/arc-icons.txt" &&
    cp engine/chromium/patches/ungoogled/LICENSE "$destination/ungoogled-chromium.txt"
}

# The pinned engine embeds the service name in a fixed-width C string. Update
# only the staged binary, before signing. A source rebuild already uses the
# personal service. Fail packaging on layout changes or an ambiguous match.
# Print the byte offset so SafeStorage can verify the string without a full scan.
configure_storage() {
  python3 - "$1" "$2" <<'PY'
import mmap
import sys

names = [b"Cra Safe Storage", b"OpenBrowser Safe", b"OpenBrowser Test"]
target = sys.argv[2].encode("ascii")
if target not in names[1:]:
    sys.exit("Unexpected Keychain service")
with open(sys.argv[1], "r+b") as binary, mmap.mmap(binary.fileno(), 0) as data:
    matches = []
    for name in names:
        start = data.find(name + b"\0")
        if start >= 0:
            if data.find(name + b"\0", start + 1) >= 0:
                sys.exit("Duplicate engine Keychain service")
            matches.append(start)
    if len(matches) != 1:
        sys.exit("Unknown engine Keychain service layout")
    offset = matches[0]
    data[offset:offset + 16] = target
    print(offset)
PY
}

# Replace helper and Chromium UI icons only on the unsigned staged copy.
brand_engine() {
  local fw="$1" icon
  python3 scripts/brand-engine.py "$fw/Versions/Current/Resources" "${2:-$APP_NAME}" || return 1
  for icon in "$fw/Versions/Current/Helpers/"*.app/Contents/Resources/app.icns; do
    [ ! -f "$icon" ] || cp resources/AppIcon.icns "$icon" || return 1
  done
}

brand_stamp() {
  cat resources/AppIcon.icns scripts/brand-engine.py engine/chromium/branding/theme/chromium/*.png | shasum | cut -c1-16
}
