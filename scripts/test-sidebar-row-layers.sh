#!/bin/bash
# SidebarRowView lazy shadow/hairline/glowFade layers, CGPath caching, scroll short-circuit, and SidebarJumpPill arrow caching.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-sidebar-row-layers.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
# Compile SidebarColors and SidebarRowView directly from SidebarRowViews.swift without its unrelated row subclasses.
{
  sed -n '1,/^enum SidebarSymbols/ { /^enum SidebarSymbols/d; p; }' Sources/OpenBrowser/UI/Sidebar/List/SidebarRowViews.swift
  sed -n '/^struct DropDecor: Equatable {/,/^private final class DropBadgeView:/ { /^private final class DropBadgeView:/d; p; }' Sources/OpenBrowser/UI/Sidebar/List/SidebarRowViews.swift
} > "$TEST_DIR/SidebarRowViewSlice.swift"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" \
  Sources/OpenBrowser/UI/ReduceMotion.swift \
  Sources/OpenBrowser/UI/PointerHover.swift \
  Sources/OpenBrowser/UI/Sidebar/List/SidebarJumpPill.swift \
  "$TEST_DIR/SidebarRowViewSlice.swift" \
  Tests/SidebarRowLayersTests.swift \
  -o "$TEST_DIR/sidebar-row-layers-tests"
"$TEST_DIR/sidebar-row-layers-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/sidebar-row-layers-tests" "$OPENBROWSER_TEST_KEEP/"
