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

# 4. (d) Variaveis de provider que os adapters declaram (model_var, effort_var,
# env_vars) tambem saem, com ou sem o prefixo. Com --model, o adapter do Claude
# exporta CLAUDE_MODEL, e o gate 2 do dogfood herdou a variavel (2026-12-10).
mapfile -t provider_vars < <(
  for a in "$ROOT"/adapters/*.sh; do
    p="$(basename "$a" .sh)"
    (
      # shellcheck source=/dev/null
      . "$a"
      for f in model_var effort_var env_vars; do
        "adapter_${p}_meta" "$f" 2>/dev/null || true
        echo
      done
    )
  done | tr ' ' '\n' | grep -E '^[A-Za-z_][A-Za-z0-9_]*$' | sort -u
)
fora="$(printf '%s\n' "${provider_vars[@]}" | grep -v '^LOOP_ENGINNER_' | tr '\n' ' ' || true)"
[ -n "$fora" ] || fail "nenhum adapter declara variavel fora do prefixo: o teste ficou vazio"
for v in "${provider_vars[@]}"; do export "$v=veneno"; done
export OUTRA_VAR_PRESERVADA="ok"
hermetic_reset
for v in "${provider_vars[@]}"; do
  [ -z "${!v+x}" ] || fail "hermetic_reset nao limpou $v, declarada por um adapter"
done
[ "${OUTRA_VAR_PRESERVADA:-}" = "ok" ] || fail "variavel nao declarada por adapter foi afetada"
unset OUTRA_VAR_PRESERVADA
printf 'ok: hermetic_reset limpa as variaveis declaradas pelos adapters (fora do prefixo: %s)\n' "${fora% }"

# 5. (e) Caminho real: as duas suites que ficaram vermelhas no J4 do dogfood
# com --model sonnet passam rodadas direto, como o juiz e a sessao as rodam,
# com CLAUDE_MODEL e as demais variaveis de provider herdadas do chamador.
veneno="$(mktemp -d)"
trap 'rm -rf "$veneno"' EXIT
for t in test-snapshots test-cli-provider-facts; do
  env CLAUDE_MODEL=sonnet CLAUDE_CONFIG_DIR="$veneno/nao-existe" CLAUDE_CODE_TMPDIR="$veneno/nao-existe" \
    bash "$ROOT/tests/$t.sh" </dev/null >/dev/null 2>&1 \
    || fail "$t.sh vermelha rodada direto com CLAUDE_MODEL herdada"
done
printf 'ok: suites que leem a configuracao passam com variaveis de provider herdadas\n'

# 6. (f) Rodadas direto por uma sessao, de dentro de um run, as suites herdam as
# variaveis que o loop exporta. Estas ficavam vermelhas (medido em 2026-12-30,
# com todas as suites e o ambiente capturado de uma sessao).
pids=()
for t in adapters-codex-claude cli-loader cli-regressions config gate2-retry history-runs; do
  env LOOP_ENGINNER_REPORT_SKIP=1 LOOP_ENGINNER_SUPERVISED=1 LOOP_ENGINNER_ENGINE=claude \
    LOOP_ENGINNER_PROVIDER=claude LOOP_ENGINNER_CLAUDE_EFFORT=medium CLAUDE_MODEL=sonnet \
    LOOP_ENGINNER_FALLBACK_CHAIN='' LOOP_ENGINNER_FAST_TEST_CMD=true LOOP_ENGINNER_PHASE_NUM=1 \
    LOOP_ENGINNER_PHASE_TITLE=X LOOP_ENGINNER_PHASE_TOTAL=1 LOOP_ENGINNER_PHASE_ATTEMPT=1 \
    LOOP_ENGINNER_PHASE_MAX_ATTEMPTS=1 LOOP_ENGINNER_RUN_START_EPOCH=1 LOOP_ENGINNER_RUN_START_HEAD=x \
    bash "$ROOT/tests/test-$t.sh" </dev/null > "$veneno/$t.log" 2>&1 &
  pids+=("$!:$t")
done
vermelhas=""
for p in "${pids[@]}"; do
  wait "${p%%:*}" || { vermelhas+=" ${p#*:}"; tail -n 5 "$veneno/${p#*:}.log" >&2; }
done
[ -z "$vermelhas" ] || fail "vermelhas com o ambiente de um run:$vermelhas"
printf 'ok: suites rodadas de dentro de um run nao herdam as variaveis do loop\n'
