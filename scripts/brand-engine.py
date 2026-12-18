#!/usr/bin/env python3
"""Replace product strings and known product PNGs in the staged Chromium v5 packs.
Keep resource IDs and alias indices intact. Never modify the vendor cache.
"""
import hashlib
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
        struct.pack_into("<I", result, 14 + 6 * i, len(result))
        result.extend(payload)
    struct.pack_into("<I", result, 14 + 6 * (len(offsets) - 1), len(result))
    if changed:
        if index(result)[1] != names:
            raise ValueError("Resource IDs changed")
        pack.write_bytes(result)
    return changed


if __name__ == "__main__":
    resources = Path(sys.argv[1]).resolve()
    if (ROOT / "vendor") in resources.parents:
        sys.exit("Expected a staged copy, not vendor")
    for name in ("chrome_100_percent.pak", "chrome_200_percent.pak", "resources.pak"):
        if (resources / name).is_file():
            print(name, "product images replaced:", update(resources / name))
    english = resources / "en.lproj/locale.pak"
    if english.is_file():
        strings = product_strings(english)
        changed = sum(update(pack, strings) for pack in resources.glob("*.lproj/locale.pak"))
        print("Localized product names replaced:", changed)
