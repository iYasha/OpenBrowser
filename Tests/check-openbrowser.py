"""Check each packaged macOS app without launching it."""
import plistlib
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUNDLE = "io.github.iyasha.openbrowser"


def info(contents):
    with (contents / "Info.plist").open("rb") as source:
        return plistlib.load(source)


def check(app, release=False):
    contents = app / "Contents"
    metadata = info(contents)
    dev = app.name == "OpenBrowserDev.app"
    name = "OpenBrowserDev" if dev else "OpenBrowser"
    identifier = BUNDLE + (".dev" if dev else "")
    assert app.stem == name and metadata["CFBundleIdentifier"] == identifier, app
    for key in ("CFBundleName", "CFBundleDisplayName", "CFBundleExecutable"):
        assert metadata[key] == name, (key, metadata[key])
    assert (contents / "MacOS" / name).is_file()
    if release:
        assert not dev
        with (ROOT / "resources/Sparkle.plist").open("rb") as source:
            sparkle = plistlib.load(source)
        assert all(metadata[k] == v for k, v in sparkle.items())
        import subprocess
        arch = subprocess.check_output(["lipo", "-archs", contents / "MacOS" / name], text=True).strip()
        suffix = {"arm64": "", "x86_64": "-intel"}[arch]
        assert metadata["SUFeedURL"] == f"https://github.com/iYasha/openbrowser/releases/latest/download/appcast{suffix}.xml"
        assert metadata["SUEnableAutomaticChecks"] and not metadata["SUAutomaticallyUpdate"]
        assert metadata["SURequireSignedFeed"] and metadata["SUVerifyUpdateBeforeExtraction"]
    else:
        assert "SUFeedURL" not in metadata and "SUPublicEDKey" not in metadata
    schemes = {s for entry in metadata.get("CFBundleURLTypes", []) for s in entry["CFBundleURLSchemes"]}
    if dev:
        assert not schemes and "CFBundleDocumentTypes" not in metadata
    else:
        assert {"http", "https", "openbrowser", "openbrowser-boost", "openbrowser-easel"} <= schemes
        assert not schemes.intersection({"cra", "cra-boost", "cra-easel"})
    dock = contents / "PlugIns" / metadata["NSDockTilePlugIn"] / "Contents"
    assert info(dock)["CFBundleIdentifier"] == identifier + ".docktile"
    frameworks = contents / "Frameworks"
    engine_name = "OpenBrowser Framework" if (frameworks / "OpenBrowser Framework.framework").is_dir() else "Cra Framework"
    helpers = frameworks / (engine_name + ".framework") / "Versions/Current/Helpers"
    engine = (helpers.parent / engine_name).read_bytes()
    service = b"OpenBrowser Test" if dev else b"OpenBrowser Safe"
    assert engine.count(service + b"\0") == 1 and b"Cra Safe Storage\0" not in engine
    offset = (contents / "Resources/StorageServiceOffset.txt").read_text().strip()
    assert offset == str(engine.index(service + b"\0")), "Wrong engine Keychain service offset"
    bundles = list(helpers.glob("*.app/Contents"))
    assert bundles, helpers
    for folder in bundles:
        helper = info(folder)
        assert helper["CFBundleIdentifier"].startswith(identifier + "."), folder
        assert helper["CFBundleDisplayName"].startswith("OpenBrowser"), folder
    alerts = [folder for folder in bundles if folder.parent.name.endswith("Alerts).app")]
    assert alerts, "Missing Chromium notification helpers"
    for folder in alerts:
        localized = list((folder / "Resources").glob("*.lproj/InfoPlist.strings"))
        assert localized, folder
        for path in localized:
            assert plistlib.loads(path.read_bytes())["CFBundleDisplayName"] == name, path
    primary = (ROOT / "brand/beyond/macOS/OpenBrowser-dark.icns").read_bytes()
    assert (contents / "Resources/AppIcon.icns").read_bytes() == primary
    for icon in helpers.glob("*.app/Contents/Resources/app.icns"):
        assert icon.read_bytes() == primary, icon
    for percent in [100, 200]:
        pack = (helpers.parent / "Resources" / f"chrome_{percent}_percent.pak").read_bytes()
        for size in [16, 32]:
            pixels = size * percent // 100
            logo = ROOT / f"brand/beyond/png/app-icon-dark/openbrowser-{pixels}.png"
            assert logo.read_bytes() in pack, (percent, pixels)
    for locale, title in [("en", b"About OpenBrowser"), ("da", b"Om OpenBrowser")]:
        data = (helpers.parent / "Resources" / (locale + ".lproj") / "locale.pak").read_bytes()
        assert title in data, locale
    import runpy
    import gzip
    branding = runpy.run_path(str(ROOT / "scripts/brand-engine.py"))
    data = (helpers.parent / "Resources/resources.pak").read_bytes()
    offsets, _ = branding["index"](data)
    filtered = sum(gzip.decompress(data[a:b]).count(branding["SEARCH_FILTER"])
                   for a, b in zip(offsets, offsets[1:]) if data[a:a + 2] == b"\x1f\x8b")
    assert filtered == len(branding["SEARCH_LISTS"]), "Chromium search settings changed"
    notices = contents / "Resources/licenses"
    assert (notices / "Upstream-MIT.txt").read_bytes() == (ROOT / "LICENSE").read_bytes()
    print(f"{name} verified with {len(bundles)} helpers")


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("--release", action="store_true")
    parser.add_argument("paths", nargs="*", type=Path, default=[Path("build/OpenBrowser.app")])
    args = parser.parse_args()
    for path in args.paths:
        check(path, args.release)
