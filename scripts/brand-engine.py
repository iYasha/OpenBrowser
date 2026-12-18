#!/usr/bin/env python3
"""Replace product strings and known product PNGs in the staged Chromium v5 packs.
Keep resource IDs and alias indices intact. Never modify the vendor cache.
"""
import gzip
import hashlib
import plistlib
import re
from pathlib import Path
import struct
import sys

ROOT = Path(__file__).resolve().parents[1]
THEME = ROOT / "engine/chromium/branding/theme/chromium"
# Digests of upstream's product icons, keyed to their actual pixel dimensions.
UPSTREAM = {
    "05e2dcc911023310d1c97c08f46aaa79f4cf4d4f0a6d67607a6e5f4d61c47d96": 128,
    "2580ceab0aa4028cdd6971a7c3799aac4dc78877f36f5d17bf73dc71e6158ca2": 48,
    "3082f17de418483c25da3c534ed0b4ec49673b06348cf6dc882a7b61f2af3bb9": 64,
    "57253ca4e1c6869b5bee7c6cb9d55e24e6bbd7d939787ef602595ab007260785": 24,
    "7b8d595c6f4411941781faf39b3429c45e27216a84766bd6267ec28ba3f584de": 32,
    "cdc3d53c1b8491e3c7b7ebe15b2648f8c7728bf5bb5e93a5a662458561c4b64f": 16,
    "d0574c5cf2fc0f752ef2c762ae9f20e8792f30787212ad5f9f5996bc220b9e24": 256,
}


def brand_alerts(helpers, display_name):
    """macOS prefers an Alerts helper's localized name over its Info.plist."""
    # Versions/Current is a symlink, but Helpers must belong to this copy.
    root = helpers.parent.resolve() / helpers.name
    changed = []
    for app in helpers.glob("*Alerts).app"):
        touched = False
        for path in (app / "Contents/Resources").glob("*.lproj/InfoPlist.strings"):
            if root not in path.resolve().parents or path.stat().st_nlink != 1:
                raise ValueError("Expected a private copy of the notification resources")
            strings = plistlib.loads(path.read_bytes())
            if strings.get("CFBundleDisplayName") == display_name:
                continue
            strings["CFBundleDisplayName"] = display_name
            path.write_bytes(plistlib.dumps(strings, fmt=plistlib.FMT_BINARY))
            touched = True
        if touched:
            changed.append(app)
    return changed


def index(data):
    version, count, aliases = struct.unpack_from("<I4xHH", data)
    if version != 5:
        raise ValueError("Unsupported Chromium resource pack version")
    entries = [struct.unpack_from("<HI", data, 12 + 6 * i) for i in range(count + 1)]
    offsets = [pos for _, pos in entries]
    start = 12 + (count + 1) * 6
    if offsets[0] != start + aliases * 4 or offsets[-1] != len(data) or offsets != sorted(offsets):
        raise ValueError("Invalid resource offsets")
    names = {key: i for i, (key, _) in enumerate(entries[:-1])}
    for i in range(aliases):
        key, target = struct.unpack_from("<HH", data, start + 4 * i)
        if target >= count:
            raise ValueError("Invalid resource alias")
        names[key] = target
    return offsets, names


def product_strings(english):
    # Match product IDs using their English text, leaving credits intact.
    # Hebrew adds the product name to "Keep in Dock" even though English
    # omits it. Use the text for that message because IDs change by release.
    data = english.read_bytes()
    offsets, names = index(data)
    branded = set()
    for key, i in names.items():
        text = data[offsets[i]:offsets[i + 1]]
        if text == b"Keep in Dock" or (b"Copyright" not in text and re.search(rb"(?<![a-zA-Z])Cra(?![a-zA-Z])", text)):
            branded.add(key)
    return branded


# Chromium also offers regional engines in its own Settings. Filter only
# the arrays used by those pickers. Preserve each row's ID and the profile DB.
SEARCH_LISTS = (
    b"this.defaultEngines=searchEnginesInfo.defaults",
    b"this.searchEngines_=pickerData.primary",
    b"this.searchEngines_=searchEngines.defaults",
    b"this.engines_=await this.browserProxy_.getMoreSearchEngines()",
)
SEARCH_FILTER = (r".filter(e=>!/^(yandex|яндекс)$/i.test(e.name)"
                 r"&&!/(^|\.)(yandex\.(com\.tr|[a-z]+)|ya\.ru)$/i.test(e.keyword))").encode()


def settings_search(payload):
    if not payload.startswith(b"\x1f\x8b"):
        return payload, 0
    script = gzip.decompress(payload)
    if b"search-engines-changed" not in script or SEARCH_FILTER in script:
        return payload, 0
    count = 0
    for assignment in SEARCH_LISTS:
        if assignment not in script:
            continue
        field, value = assignment.split(b"=", 1)
        count += script.count(assignment)
        script = script.replace(assignment, field + b"=(" + value + b")" + SEARCH_FILTER)
    return (gzip.compress(script, mtime=0), count) if count else (payload, 0)


def update(pack, branded=None):
    data = pack.read_bytes()
    offsets, names = index(data)
    if branded is not None:
        if data[4] != 1:
            raise ValueError("Unexpected locale encoding")
        selected = {names[key] for key in branded if key in names}
        # Never edit shared text if it also serves an unrelated ID.
        selected.difference_update(i for key, i in names.items() if key not in branded)
        if not selected:
            return 0
    result = bytearray(data[:offsets[0]])
    changed = 0
    pickers = 0
    for i, (a, b) in enumerate(zip(offsets, offsets[1:])):
        payload = data[a:b]
        if branded is not None:
            if i in selected:
                # A localized suffix can be attached directly to the name.
                payload, n = re.subn(rb"Cra(?!sh)", b"OpenBrowser", payload)
                changed += n
        elif payload.startswith(b"\x89PNG"):
            width = UPSTREAM.get(hashlib.sha256(payload).hexdigest())
            if width:
                payload = (THEME / f"product_logo_{width}.png").read_bytes()
                changed += 1
        elif pack.name == "resources.pak":
            payload, n = settings_search(payload)
            pickers += n
        struct.pack_into("<I", result, 14 + 6 * i, len(result))
        result.extend(payload)
    struct.pack_into("<I", result, 14 + 6 * (len(offsets) - 1), len(result))
    if pickers:
        if pickers != len(SEARCH_LISTS):
            raise ValueError("Chromium search settings changed, check all picker assignments")
        print("Chromium search lists filtered:", pickers)
    if changed or pickers:
        if index(result)[1] != names:
            raise ValueError("Resource IDs changed")
        pack.write_bytes(result)
    return changed


if __name__ == "__main__":
    resources = Path(sys.argv[1]).resolve()
    if (ROOT / "vendor") in resources.parents:
        sys.exit("Expected a staged copy, not vendor")
    if len(sys.argv) > 2:
        brand_alerts(resources.parent / "Helpers", sys.argv[2])
    for name in ("chrome_100_percent.pak", "chrome_200_percent.pak", "resources.pak"):
        if (resources / name).is_file():
            print(name, "product images replaced:", update(resources / name))
    english = resources / "en.lproj/locale.pak"
    if english.is_file():
        strings = product_strings(english)
        changed = sum(update(pack, strings) for pack in resources.glob("*.lproj/locale.pak"))
        print("Localized product names replaced:", changed)
