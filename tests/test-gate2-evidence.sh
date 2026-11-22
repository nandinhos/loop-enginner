#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cd "$TMP"
LOOP_ENGINNER_LIB_ONLY=1 source "$ROOT/lib/loop.sh"
TEST_CMD=true
gate2_tests_pass "$TMP/success.log"
grep -qx 'LOOP-ENGINNER-GATE2 exit=0' "$TMP/success.log" || { printf 'FAIL: resultado silencioso sem evidencia\n' >&2; exit 1; }
TEST_CMD=false
if gate2_tests_pass "$TMP/failure.log"; then exit 1; fi
grep -qx 'LOOP-ENGINNER-GATE2 exit=1' "$TMP/failure.log" || { printf 'FAIL: falha sem evidencia\n' >&2; exit 1; }
printf 'ok: Gate 2 registra exit code em testes silenciosos\n'
