#!/usr/bin/env bash
# Andamento do gate 2 no painel: a linha G2 conta as linhas "PASS|FAIL ... [n/total]"
# que o comando de teste escreve no log do ciclo atual. Sem elas, texto de antes.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

REPO="$TMP/repo"
LOGS="$REPO/.loop-enginner/logs"
mkdir -p "$REPO/.loop-enginner/state" "$LOGS"
git -C "$REPO" init -q

estado() { # <ciclo> <gates>
  printf 'META\t%s\t%s\n' status running started 1700000000 test_cmd 'bash suite.sh' \
    phase_cur 8 cycle "$1" cycle_max 3 gate G2 > "$REPO/.loop-enginner/state/run.tsv"
  printf 'PHASE\t8\trunning\t%s\t%s\tFase oito\nTASK\t8\t1\trunning\tTask\n' "$1" "$2" \
    >> "$REPO/.loop-enginner/state/run.tsv"
}
linha_g2() { # <largura>
  LOOP_ENGINNER_WATCH_COLS="$1" LOOP_ENGINNER_WATCH_LINES=44 \
    bash "$ROOT/lib/loop-watch.sh" --once --no-color "$REPO" | grep -o 'G2 Testes · [^│]*'
}

estado 1 'pass pass run pending'
antes='Rodando testes (bash suite.sh)'
assert_contains "$(linha_g2 120)" "$antes" 'sem log, vale o texto de antes'

log="$LOGS/phase-08.test-1.log"
# Nada disto e andamento: contagem no meio da linha, sem PASS/FAIL, recuada,
# maior que o total, total zero ou numero grande demais.
printf '%s\n' 'PASS a [1/9] ok' '[3/4] building' '    | FAIL b [2/9]' 'PASS c [10/9]' \
  'PASS d [0/0]' 'PASS e [1/99999999999999999999]' > "$log"
assert_contains "$(linha_g2 120)" "$antes" 'linha fora do formato virou andamento'

printf 'PASS tests/test-a.sh (saida 0, 3s) [1/87]\n' > "$log"
assert_contains "$(linha_g2 120)" '1 de 87 testes · nenhuma falha' 'andamento do juiz'
printf 'FAIL test-b.sh (exit 1, 3s) [2/87]\n' >> "$log"
assert_contains "$(linha_g2 120)" '2 de 87 testes · 1 falha ' 'uma falha'
printf 'FAIL test-c.sh (exit 1, 3s) [3/87]\nsaida solta\nPASS test-d' >> "$log"
for largura in 80 96 120; do
  assert_contains "$(linha_g2 "$largura")" '3 de 87 testes · 2 falhas' "duas falhas em W=$largura"
done
printf 'ok: conta pelo log do gate 2 e ignora linha fora do formato\n'

# Outro ciclo tem outro log, e so o gate 2 em curso mostra andamento.
estado 2 'pass pass run pending'
assert_contains "$(linha_g2 120)" "$antes" 'andamento do ciclo anterior'
estado 1 'pass pass pass run'
assert_contains "$(linha_g2 120)" 'Suíte de testes verde' 'gate 2 ja aprovado'
estado 1 'pass pass fail pending'
assert_contains "$(linha_g2 120)" 'Suíte de testes falhou' 'gate 2 ja reprovado'
printf 'ok: andamento so do ciclo atual e do gate em curso\n'
