#!/bin/bash
# Use the same Sparkle signing identity for archives, feeds and channel changes.
# Pass a CI key on stdin so it never appears in process arguments.
set -euo pipefail
SIGN="$(dirname "$0")/../vendor/sparkle/bin/sign_update"
if [ -n "${SPARKLE_PRIVATE_KEY:-}" ]; then
  printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SIGN" --ed-key-file - "$@"
else
  "$SIGN" --account openbrowser "$@"
fi
