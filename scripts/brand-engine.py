#!/usr/bin/env python3
"""Swap only known product PNG resources in the staged Chromium v5 packs.
Keep resource IDs and alias indices intact. Never modify the vendor cache.
"""
import hashlib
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


def update(pack):
    data = pack.read_bytes()
    version, count, aliases = struct.unpack_from("<I4xHH", data)
    if version != 5:
        sys.exit("Unexpected Chromium resource pack format in " + pack.name)
    offsets = [struct.unpack_from("<I", data, 14 + 6 * i)[0] for i in range(count + 1)]
    if offsets[0] != 12 + (count + 1) * 6 + aliases * 4 or offsets[-1] != len(data) or offsets != sorted(offsets):
        sys.exit("Invalid resource offsets in " + pack.name)
    result = bytearray(data[:offsets[0]])
    changed = 0
    for i, (a, b) in enumerate(zip(offsets, offsets[1:])):
        payload = data[a:b]
        if payload.startswith(b"\x89PNG"):
            width = UPSTREAM.get(hashlib.sha256(payload).hexdigest())
            if width:
                payload = (THEME / f"product_logo_{width}.png").read_bytes()
                changed += 1
        struct.pack_into("<I", result, 14 + 6 * i, len(result))
        result.extend(payload)
    struct.pack_into("<I", result, 14 + 6 * count, len(result))
    if changed:
        pack.write_bytes(result)
        print(f"{pack.name}: replaced {changed} product images")


if __name__ == "__main__":
    resources = Path(sys.argv[1]).resolve()
    if (ROOT / "vendor") in resources.parents:
        sys.exit("Expected a staged copy, not vendor")
    for name in ("chrome_100_percent.pak", "chrome_200_percent.pak", "resources.pak"):
        if (resources / name).is_file():
            update(resources / name)
