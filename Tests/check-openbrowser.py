"""Check each packaged macOS app without launching it."""
import plistlib
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUNDLE = "io.github.iyasha.openbrowser"


def info(contents):
    with (contents / "Info.plist").open("rb") as source:
        return plistlib.load(source)


def check(app):
    contents = app / "Contents"
    metadata = info(contents)
    dev = app.name == "OpenBrowserDev.app"
    name = "OpenBrowserDev" if dev else "OpenBrowser"
    identifier = BUNDLE + (".dev" if dev else "")
    assert app.stem == name and metadata["CFBundleIdentifier"] == identifier, app
    for key in ("CFBundleName", "CFBundleDisplayName", "CFBundleExecutable"):
        assert metadata[key] == name, (key, metadata[key])
    assert (contents / "MacOS" / name).is_file()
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
    bundles = list(helpers.glob("*.app/Contents"))
    assert bundles, helpers
    for folder in bundles:
        helper = info(folder)
        assert helper["CFBundleIdentifier"].startswith(identifier + "."), folder
        assert helper["CFBundleDisplayName"].startswith("OpenBrowser"), folder
    notices = contents / "Resources/licenses"
    assert (notices / "Cra.txt").read_bytes() == (ROOT / "LICENSE").read_bytes()
    print(f"{name} verified with {len(bundles)} helpers")


if __name__ == "__main__":
    for path in sys.argv[1:] or ["build/OpenBrowser.app"]:
        check(Path(path))
