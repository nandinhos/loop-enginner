#!/usr/bin/env bash
# test-hermetic.sh — testa o isolamento hermetico de variaveis LOOP_ENGINNER_*.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

# 1. (a) Com o ambiente hostil exportado, carrega o helper, chama hermetic_reset
# e exige compgen -v LOOP_ENGINNER_ vazio.
export LOOP_ENGINNER_FALLBACK_CHAIN="nao-existe"
export LOOP_ENGINNER_TEST_CMD="false"
export LOOP_ENGINNER_VERIFY="off"
export LOOP_ENGINNER_MAX_CYCLES="1"
export OUTRA_VAR_PRESERVADA="ok"

[ -f "$ROOT/tests/hermetic.sh" ] || fail "tests/hermetic.sh nao encontrado"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset

rem="$(compgen -v LOOP_ENGINNER_ || true)"
[ -z "$rem" ] || fail "variaveis LOOP_ENGINNER_ remanescentes apos hermetic_reset: $rem"
[ "${OUTRA_VAR_PRESERVADA:-}" = "ok" ] || fail "variavel fora do prefixo LOOP_ENGINNER_ foi afetada"
unset OUTRA_VAR_PRESERVADA
printf 'ok: hermetic_reset limpa variaveis LOOP_ENGINNER_ e preserva outras\n'

# 2. (b) Exige que tests/run-tests.sh carregue o helper e chame hermetic_reset antes do laco.
run_tests_file="$ROOT/tests/run-tests.sh"
[ -f "$run_tests_file" ] || fail "tests/run-tests.sh nao encontrado"

grep -q 'hermetic\.sh' "$run_tests_file" \
  || fail "tests/run-tests.sh nao carrega tests/hermetic.sh"
grep -q 'hermetic_reset' "$run_tests_file" \
  || fail "tests/run-tests.sh nao chama hermetic_reset"

reset_line="$(grep -n 'hermetic_reset' "$run_tests_file" | head -n 1 | cut -d: -f1)"
loop_line="$(grep -n 'for .* in ' "$run_tests_file" | head -n 1 | cut -d: -f1)"

[ -n "$reset_line" ] && [ -n "$loop_line" ] \
  || fail "nao foi possivel identificar as linhas de hermetic_reset e do laco em run-tests.sh"
[ "$reset_line" -lt "$loop_line" ] \
  || fail "hermetic_reset deve ser chamado antes do laco das suites em run-tests.sh"

printf 'ok: tests/run-tests.sh carrega helper e chama hermetic_reset antes do laco\n'

# 3. (c) Com o ambiente hostil exportado, roda tests/test-loop-mock.sh depois de hermetic_reset e exige exit 0.
export LOOP_ENGINNER_FALLBACK_CHAIN="nao-existe"
export LOOP_ENGINNER_TEST_CMD="false"
export LOOP_ENGINNER_VERIFY="off"
export LOOP_ENGINNER_MAX_CYCLES="1"

hermetic_reset
bash "$ROOT/tests/test-loop-mock.sh" >/dev/null 2>&1 \
  || fail "test-loop-mock.sh falhou apos hermetic_reset sob ambiente hostil"

printf 'ok: test-loop-mock.sh passa sob ambiente hostil apos hermetic_reset\n'
