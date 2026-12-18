#!/bin/bash
# Current-document extraction in WebKit's real DOM, using the production bounded isolated script.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-ask-content.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" \
  Tests/AskOnPageContentTests.swift -o "$TEST_DIR/ask-content-tests"
python3 - "$TEST_DIR/ask-content-tests" <<'PYHTTP'
import http.server, subprocess, sys, threading
server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), http.server.SimpleHTTPRequestHandler)
threading.Thread(target=server.serve_forever, daemon=True).start()
try:
    origin = "http://127.0.0.1:" + str(server.server_port)
    result = subprocess.run([sys.argv[1], origin + "/Tests/Fixtures/AskOnPage/article.html"])
finally:
    server.shutdown()
    server.server_close()
sys.exit(result.returncode)
PYHTTP
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/ask-content-tests" "$OPENBROWSER_TEST_KEEP/"
