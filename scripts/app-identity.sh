# Sourced at the repository root by the macOS bundle builders.
APP_NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' resources/Info.plist)"
APP_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' resources/Info.plist)"

# The prebuilt Chromium framework locates the helpers by executable and directory
# name. Change only the identifiers and display names of the copies we sign.
brand_helper() {
  local plist="$1" prefix="$2" id name
  id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")" || return 1
  case "$id" in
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
    cp LICENSE "$destination/Cra.txt" &&
    cp brand/arc-icons/LICENSE "$destination/arc-icons.txt" &&
    cp engine/chromium/patches/ungoogled/LICENSE "$destination/ungoogled-chromium.txt"
}
