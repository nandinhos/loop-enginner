#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
printf '#!/bin/sh\necho sandbox-indisponivel >&2\nexit 1\n' > "$TMP/bin/bwrap"
chmod +x "$TMP/bin/bwrap"
for test_script in test-isolate.sh test-isolate-run.sh test-isolate-drift-hint.sh test-isolate-state.sh \
                   test-isolate-sockets.sh test-isolate-alias.sh test-isolate-lock.sh \
                   test-isolate-home-sockets.sh test-isolate-claude.sh test-isolate-opencode.sh \
                   test-isolate-sail.sh test-isolate-agy-preflight.sh; do
  if PATH="$TMP/bin:/usr/bin:/bin" CI_REQUIRE_BWRAP=1 bash "$ROOT/tests/$test_script" > "$TMP/out" 2>&1; then
    printf 'FAIL: %s aceitou isolamento indisponivel em CI\n' "$test_script" >&2
    exit 1
  fi
  grep -q 'isolamento obrigatorio' "$TMP/out" || { cat "$TMP/out"; exit 1; }
done
printf 'ok: CI recusa suites de isolamento puladas\n'
