#!/bin/bash
# Recreate all app icon catalogs and system previews from the supplied Beyond kit.
set -euo pipefail
cd "$(dirname "$0")/.."
cp brand/beyond/macOS/OpenBrowser-dark.icns resources/AppIcon.icns
python3 scripts/make-layered-app-icons.py --catalogs
swift scripts/make-app-icons.swift
scripts/compile-app-icon.sh build/app-icon
cp build/app-icon/segments-glass.png resources/app-icons/
