#!/usr/bin/env python3
"""Assemble Icon Composer catalogs from the supplied Beyond mark PNGs.
Stable IDs preserve existing macOS Dock and iOS alternate icon preferences.
"""
from pathlib import Path
import json
import shutil
import sys

ROOT = Path(__file__).resolve().parents[1]
MARKS = ["segments", "original", "mono", "violet"]
BACKGROUNDS = {"sand": "191B22", "silver": "C5FF80", "midnight": "090A10", "blue": "F5F5F5",
               "violet": "6940AC", "forest": "095945", "amber": "FFB942", "coral": "FB7C70"}
NAMED = {("segments", "sand"): "segments", ("original", "silver"): "original", ("segments", "midnight"): "midnight",
         ("mono", "blue"): "mono", ("violet", "violet"): "violet"}


def icon_id(mark, background):
    return NAMED.get((mark, background), f"{mark}-{background}")


def ids():
    return [icon_id(m, b) for m in MARKS for b in BACKGROUNDS if (m, b) != ("segments", "sand")]


def catalog(path, mark, background):
    # Preserve the 120 pt square source canvas. The original art has scale .82
    # inside a 110 pt tile. The OS adds its own rounded mask and outer padding.
    light = background in ("silver", "blue", "amber", "coral")
    ink = {"segments": ("graphite", "lime"), "original": ("graphite", "white"),
           "mono": ("black", "white"), "violet": ("graphite", "lime")}[mark][not light]
    scale = {"segments": .82, "original": .82, "mono": .82, "violet": .72}[mark] * 120 / 110
    colour = BACKGROUNDS[background]
    rgb = ",".join(f"{int(colour[i:i+2], 16) / 255:.5f}" for i in (0, 2, 4))
    icon = {
        "fill": {"solid": "srgb:" + rgb + ",1.00000"},
        "groups": [{"name": "Beyond", "layers": [{
            "name": "OpenBrowser", "image-name": "beyond.png", "glass": False,
            "position": {"scale": scale, "translation-in-points": [0, 0]}
        }], "translucency": {"enabled": False, "value": 0}, "shadow": {"kind": "neutral", "opacity": 0},
            "specular": False}],
        "supported-platforms": {"circles": ["watchOS"], "squares": "shared"}
    }
    assets = path / "Assets"
    assets.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(ROOT / "brand" / "beyond" / "png" / ("mark-" + ink) / "openbrowser-1024.png",
                    assets / "beyond.png")
    (path / "icon.json").write_text(json.dumps(icon, indent=2) + "\n")


def main():
    if sys.argv[1:] == ["--list"]:
        print("\n".join(ids()))
        return
    if sys.argv[1:] == ["--catalogs"]:
        for (mark, background), key in NAMED.items():
            name = "AppIcon.icon" if key == "segments" else "AppIcon-" + key.title() + ".icon"
            catalog(ROOT / "iOS/OpenBrowser/Resources" / name, mark, background)
            if key in ("segments", "original"):
                catalog(ROOT / "resources" / name, mark, background)
        return
    if len(sys.argv) != 2 or sys.argv[1].startswith("-"):
        sys.exit("usage: make-layered-app-icons.py <out dir> | --list | --catalogs")
    for mark in MARKS:
        for background in BACKGROUNDS:
            if (mark, background) != ("segments", "sand"):
                path = Path(sys.argv[1]) / ("AppIcon-" + icon_id(mark, background) + ".icon")
                catalog(path, mark, background)
                print(path)


if __name__ == "__main__":
    main()
