#!/usr/bin/env bash
# Roda a suite inteira (test-*.sh) e resume COMMAND/EXIT/RESULT por arquivo.
# SUITE_JOBS=N define quantas ao mesmo tempo (padrao: nucleos, ate 8; 1 = em serie).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/tests/hermetic.sh"
hermetic_reset
. "$ROOT/tests/suites.sh"

jobs="${SUITE_JOBS:-$(suites_jobs_padrao)}"
unset SUITE_JOBS
suites_jobs_ok "$jobs" || { printf 'SUITE_JOBS invalido: use um inteiro de 1 a 99\n' >&2; exit 2; }
saida="$(mktemp -d)" || exit 2
trap 'suites_stop; rm -rf "$saida"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

suites=("$ROOT"/tests/test-*.sh)
feitas=0
suites_done() {
  local name="${1##*/}"
  feitas=$((feitas + 1))
  printf '\n=== %s ===\n' "$name"
  cat "$saida/$name.out"
  if [ "${SUITES_RC[$1]}" -eq 0 ]; then
    printf 'PASS %s (%ss) [%s/%s]\n' "$name" "${SUITES_SECS[$1]}" "$feitas" "${#suites[@]}"
  else
    printf 'FAIL %s (exit %s, %ss) [%s/%s]\n' "$name" "${SUITES_RC[$1]}" "${SUITES_SECS[$1]}" "$feitas" "${#suites[@]}"
  fi
}
suites_run "$jobs" 1200 "$saida" "${suites[@]}"

pass=0
fail=0
vermelhas=()
for t in "${suites[@]}"; do
  if [ "${SUITES_RC[$t]:-sem resultado}" = 0 ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    vermelhas+=("${t##*/}")
  fi
done

[ "$fail" -eq 0 ] || printf '\nVERMELHAS: %s\n' "${vermelhas[*]}"
printf '\nRESULT: %s passaram, %s falharam\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
