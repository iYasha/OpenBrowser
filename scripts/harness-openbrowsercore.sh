# Sourced by a harness that compiles app files on top of OpenBrowserCore (not a harness itself: no `test-`).
#
# Builds OpenBrowserCore once as a library, libOpenBrowserCore.dylib and its module, with the harness's
# OPENBROWSER_TEST_SWIFTC_FLAGS (coverage, a sanitizer), and keeps it under build/harness-openbrowsercore/, keyed
# on OpenBrowserCore's sources, those flags and the compiler. The next harness, and the next run, link it
# instead of compiling OpenBrowserCore's 370 files again: that was most of every such harness's time. A change
# to OpenBrowserCore compiles only what it reaches (inc-<flags> keeps the objects), and the harnesses link the
# library from live-<flags>, so one compiled before is used again while OpenBrowserCore's module stays the same.
#
# After sourcing, "${OPENBROWSERCORE[@]}" goes on the harness's swiftc line in place of OpenBrowserCore's sources.
# It links the library, adds Sources/OpenBrowser/App/OpenBrowserCoreExports.swift (so app files see OpenBrowserCore as they
# do in the app) and passes -j, so swiftc compiles on every core. With OPENBROWSER_TEST_KEEP set, the
# library is kept next to the test binaries, for coverage.py's llvm-cov.

openbrowsercore_build() {
  local root jobs build_jobs flags tag key cache dir tmp live f
  root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  jobs="${OPENBROWSER_SWIFTC_JOBS:-$(sysctl -n hw.ncpu)}"
  build_jobs="${OPENBROWSER_CORE_BUILD_JOBS:-$jobs}"
  flags="${OPENBROWSER_TEST_SWIFTC_FLAGS:-}"
  local sources=("$root"/Packages/OpenBrowserCore/Sources/OpenBrowserCore/*.swift "$root"/Packages/OpenBrowserCore/Sources/OpenBrowserCore/Perf/*.swift "$root"/Packages/OpenBrowserCore/Sources/OpenBrowserCore/Mobile/*.swift "$root"/Packages/OpenBrowserCore/Sources/OpenBrowserCore/Design/*.swift)
  tag="$(printf '%s\n' "$flags" "$(xcrun swiftc --version 2>&1)" | shasum | cut -c1-12)"
  key="$({ printf '%s\n' "${sources[@]#"$root"/}"; cat "${sources[@]}"; } | shasum | cut -c1-12)"
  cache="$root/build/harness-openbrowsercore"
  dir="$cache/$tag-$key"
  # Another build of it holds inc-<flags> (scripts/suites.py and coverage.py build it first while their on-screen lane
  # starts beside): wait for that one and link what it made. Compiling all of OpenBrowserCore beside it took one CI core 473 s
  # (8 Dec 2026). Past OPENBROWSER_CORE_WAIT seconds (600) or once that build is gone without one, it builds here as below.
  local holder waited=0 nopid=0 limit=$(( ${OPENBROWSER_CORE_WAIT:-600} * 5 ))
  while [ ! -f "$dir/libOpenBrowserCore.dylib" ] && [ -d "$cache/inc-$tag.lock" ] && [ "$waited" -lt "$limit" ]; do
    holder="$(cat "$cache/inc-$tag.lock/pid" 2>/dev/null || true)"
    if [ -n "$holder" ]; then
      kill -0 "$holder" 2>/dev/null || break
    else
      # Taken a moment ago and its pid not written yet, or left by a build that died right after taking it.
      nopid=$((nopid + 1))
      [ "$nopid" -lt 10 ] || break
    fi
    sleep 0.2
    waited=$((waited + 1))
  done
  if [ ! -f "$dir/libOpenBrowserCore.dylib" ]; then
    mkdir -p "$cache"
    tmp="$(mktemp -d "$cache/.building.XXXXXX")"
    echo "Building OpenBrowserCore for the harnesses (again only when it changes)" >&2
    # Incrementally, in inc-<flags>, which keeps each file's object and what it depends on: after a change to OpenBrowserCore
    # only what the change reaches compiles again, about 5 s where all of it took 30 to 120. One build at a time uses
    # that folder (inc-<flags>.lock holds its pid); another, such as a harness started by hand alongside, compiles all
    # of OpenBrowserCore as before.
    local inc="$cache/inc-$tag" compiler=xcrun incremental=() out status=0
    out="$tmp"
    if mkdir "$inc.lock" 2>/dev/null || ! kill -0 "$(cat "$inc.lock/pid" 2>/dev/null)" 2>/dev/null; then
      echo $$ > "$inc.lock/pid"
      mkdir -p "$inc"
      python3 -I - "$inc" "${sources[@]}" > "$inc/map.json" <<'EOF'
import json, os, sys
inc, sources = sys.argv[1], sys.argv[2:]
files = {"": {"swift-dependencies": os.path.join(inc, "master.swiftdeps")}}
for source in sources:
    stem = os.path.join(inc, source.split("/Sources/OpenBrowserCore/", 1)[-1][:-len(".swift")].replace("/", "_"))
    files[source] = {"object": stem + ".o", "swift-dependencies": stem + ".swiftdeps"}
json.dump(files, sys.stdout, indent=1)
EOF
      # Not through scripts/harness-cache/xcrun: this compile is incremental on its own, and writes more than its -o.
      # Into the same paths every time: other arguments than the last build's compile everything again. A file is
      # changed when its bytes are, not its date: a checkout, a rebase or CI's restored cache touches them all.
      compiler=/usr/bin/xcrun out="$inc/out"
      incremental=(-incremental -enable-incremental-file-hashing -output-file-map "$inc/map.json")
      mkdir -p "$out"
    fi
    # $flags unquoted on purpose: it is a list of swiftc flags, as on every harness's line.
    # shellcheck disable=SC2086
    "$compiler" swiftc -swift-version 5 -parse-as-library $flags -j "$build_jobs" ${incremental[@]+"${incremental[@]}"} \
        -emit-library -emit-module -module-name OpenBrowserCore -emit-module-path "$out/OpenBrowserCore.swiftmodule" \
        -Xlinker -install_name -Xlinker @rpath/libOpenBrowserCore.dylib \
        "${sources[@]}" -o "$out/libOpenBrowserCore.dylib" || status=$?
    if [ ${#incremental[@]} != 0 ]; then
      [ "$status" != 0 ] || cp "$out"/libOpenBrowserCore.dylib "$out"/OpenBrowserCore.* "$tmp/" || status=$?
      rm -rf "$inc.lock"
    fi
    if [ "$status" != 0 ]; then
      rm -rf "$tmp"
      return 1
    fi
    # The older OpenBrowserCore built with these flags; never this one, which a harness started alongside
    # may have put in place and be linking or running against right now.
    for old in "$cache/$tag"-*; do [ "$old" = "$dir" ] || rm -rf "$old"; done
    # Another harness got there first: keep its copy (mv onto a folder would move this one inside it).
    if [ -d "$dir" ]; then rm -rf "$tmp"; else mv "$tmp" "$dir" 2>/dev/null || rm -rf "$tmp"; fi
  fi
  # Harnesses compile against live-<flags>, which holds this library under one path whatever OpenBrowserCore's sources are.
  # scripts/harness-cache/xcrun keys a Swift library by its module, so a harness compiled before is used again when
  # only the insides of OpenBrowserCore's functions changed (most changes to it), and it loads this library when it runs.
  # Each file is renamed into place: a harness still running keeps the copy it opened.
  live="$cache/live-$tag"
  mkdir -p "$live"
  for f in libOpenBrowserCore.dylib OpenBrowserCore.swiftmodule OpenBrowserCore.swiftdoc OpenBrowserCore.abi.json OpenBrowserCore.swiftsourceinfo; do
    if [ -f "$dir/$f" ] && ! cmp -s "$dir/$f" "$live/$f"; then
      cp "$dir/$f" "$live/.$f.$$"
      mv -f "$live/.$f.$$" "$live/$f"
    fi
  done
  OPENBROWSERCORE=(-j "$jobs" -I "$live" -L "$live" -lOpenBrowserCore
           -Xlinker -rpath -Xlinker "$live" -Xlinker -rpath -Xlinker @executable_path
           "$root/Sources/OpenBrowser/App/OpenBrowserCoreExports.swift")
  [ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$live/libOpenBrowserCore.dylib" "$OPENBROWSER_TEST_KEEP/"
}

openbrowsercore_build
