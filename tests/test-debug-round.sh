#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

BIN="$TMP/bin"
mkdir -p "$BIN"
cat > "$BIN/codex" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
prompt="$(cat)"
printf 'impl\n' >> "$MOCK_CALLS"
if [[ "$prompt" == *'## Protocolo da rodada'* ]]; then
  if [[ "$MOCK_MODE" = sucesso || "$MOCK_MODE" = cauda ]]; then
    printf 'corrigido\n' > ok.txt
    exit 0
  fi
  for campo in tipo sintoma causa correcao prevencao; do
    printf 'prefixo LOOP-LESSON %s: marcador-do-mock\n' "$campo"
    printf 'LOOP-LESSON %s: marcador-do-mock\n' "$campo"
  done
fi
if [ "$MOCK_MODE" = cauda ]; then exit 0; fi
if [ "$MOCK_MODE" = causa_bloqueada ]; then
  mkdir .loop-enginner/state/recovery/phase-01-last-cause.txt
fi
printf 'falha do mock\n'
exit 1
MOCK
cat > "$TMP/hook" <<'HOOK'
#!/usr/bin/env bash
printf '%s\t%s\n' "$1" "$2" >> "$MOCK_EVENTS"
HOOK
chmod +x "$BIN/codex" "$TMP/hook"

init_case() {
  REPO="$TMP/$1"
  STATE="$REPO/.loop-enginner/state"
  LOG="$REPO.out"
  CALLS="$REPO.calls"
  : > "$CALLS"
  git_init_repo "$REPO"
  printf '## Phase 1: Corrigir falha\n- [ ] Criar ok.txt\n' > "$REPO/PHASES.md"
  git -C "$REPO" add PHASES.md
  git -C "$REPO" commit -qm 'plano inicial'
}

run_case() (
  cd "$REPO"
  unset LOOP_ENGINNER_DEBUG_ROUNDS
  if [ -n "${DEBUG_ENV:-}" ]; then export LOOP_ENGINNER_DEBUG_ROUNDS="$DEBUG_ENV"; fi
  MOCK_MODE="$1" MOCK_CALLS="$CALLS" MOCK_EVENTS="$REPO.events" \
    LOOP_ENGINNER_HOOK="$TMP/hook" LOOP_ENGINNER_MAX_RECOVERIES=3 \
    LOOP_ENGINNER_SUPERVISOR_INTERVAL=1 LOOP_ENGINNER_SUPERVISE=on \
    PATH="$BIN:$PATH" bash "$CLI" run --engine codex --fallback-chain= \
    --no-verify --test-cmd 'for i in $(seq 1 65); do echo "linha $i"; done; test -f ok.txt' \
    "${@:2}" PHASES.md > "$LOG" 2>&1
)

assert_calls() {
  [ "$(wc -l < "$CALLS")" -eq "$1" ] || fail "esperadas $1 sessoes em $REPO"
}

init_case sucesso
run_case sucesso --max-cycles 2 --no-supervise || { cat "$LOG"; fail 'rodada deveria concluir a fase'; }
assert_calls 3
assert git -C "$REPO" cat-file -e HEAD:ok.txt
assert awk -F '\t' '$2 == "phase_commit" && $4 ~ /[|]3$/ { ok = 1 } END { exit !ok }' "$STATE/history.tsv"
mapfile -t prompts < <(find "$REPO/.loop-enginner" -name '*.cycle-*.txt' ! -name '*.prompt.txt')
[ "${#prompts[@]}" -eq 3 ] || fail 'esperados tres prompts'
prompt=$(find "$REPO/.loop-enginner" -name 'phase-01.cycle-3.txt')
for trecho in '## Trilha completa das causas' '### Ciclo 1 — gate 0' '### Ciclo 2 — gate 0' \
  '**Isolar**' '**Hipóteses**' '**Documentação oficial**' '**Causa raiz**' \
  '**Corrigir a classe' Context7 systematic-debugging; do
  assert grep -Fq "$trecho" "$prompt"
done
assert_not grep -Eq '^LOOP-LESSON (tipo|sintoma|causa|correcao|prevencao):' "$prompt"
assert grep -q $'^debug_start\trodada 1/1' "$REPO.events"

init_case cauda
run_case cauda --max-cycles 1 --no-supervise || { cat "$LOG"; fail 'rodada deveria corrigir o gate 2'; }
assert_calls 2
prompt=$(find "$REPO/.loop-enginner" -name 'phase-01.cycle-2.txt')
assert grep -Fq '### Ciclo 1 — gate 2' "$prompt"
assert grep -Fxq 'linha 65' "$prompt"
assert_not grep -Fxq 'linha 1' "$prompt"

init_case esgotado
if run_case falha --max-cycles 1; then fail 'gates esgotados deveriam reprovar o run'; fi
assert_calls 2
assert grep -qx $'META\tsupervisor_state\tgates_exhausted' "$STATE/recovery.tsv"
assert grep -qx $'META\tretries_used\t0' "$STATE/recovery.tsv"
assert grep -qx $'META\tfail_kind\tgates' "$STATE/run.tsv"
assert test -f "$STATE/report.md"
assert grep -Fq 'FALHOU apos 1 ciclos e 1 rodada(s) de debug' "$LOG"

init_case desligado
if run_case falha --no-supervise --max-cycles 1 --debug-rounds 0; then fail 'ciclo vermelho deveria reprovar'; fi
assert_calls 1
assert grep -Fq 'FALHOU apos 1 ciclos (' "$LOG"
assert_not grep -E 'FALHOU.*rodada' "$LOG"
if run_case falha --resume --no-supervise; then fail 'retomada com rodada desativada deveria reprovar'; fi
assert_calls 2
if DEBUG_ENV=1 run_case falha --resume --no-supervise; then fail 'retomada com rodada vermelha deveria reprovar'; fi
assert_calls 4
if DEBUG_ENV=1 run_case falha --resume --no-supervise --debug-rounds=0; then
  fail 'retomada com rodada desativada na CLI deveria reprovar'
fi
assert_calls 5

init_case duas
if run_case falha --no-supervise --max-cycles 1 --debug-rounds=2; then fail 'rodadas vermelhas deveriam reprovar'; fi
assert_calls 3
prompt=$(find "$REPO/.loop-enginner" -name 'phase-01.cycle-3.txt')
assert grep -Fq '### Ciclo 2 — gate 0' "$prompt"
assert_not grep -Fq 'marcador-do-mock' "$prompt"

for valor in -1 x; do
  init_case "invalido-$valor"
  if run_case falha --debug-rounds "$valor"; then fail "valor invalido aceito: $valor"; fi
  assert_calls 0
  assert grep -Fq "Valor invalido para --debug-rounds: '$valor'. Use um inteiro >= 0." "$LOG"
done

init_case ambiente
if DEBUG_ENV=0 run_case falha --no-supervise --max-cycles 1; then fail 'ciclo vermelho deveria reprovar'; fi
assert_calls 1
assert grep -Fq 'FALHOU apos 1 ciclos (' "$LOG"
assert grep -qx $'debug_rounds\t0' "$STATE/session.tsv"
assert grep -qx $'META\tdebug_round\t' "$STATE/run.tsv"

init_case causa-bloqueada
if run_case causa_bloqueada --no-supervise --max-cycles 1; then
  fail 'falha ao gravar a causa deveria reprovar a fase'
fi
assert_calls 1
causes="$STATE/recovery/phase-01-causes.md"
if [ ! -f "$causes" ] || [ -s "$causes" ]; then
  cat "$LOG"
  fail 'a trilha deve ficar vazia quando a gravacao da causa falha'
fi
assert grep -Fq 'Nao foi possivel gravar a ultima causa em ' "$LOG"

printf 'ok: rodada de debug, trilha, configuracao e encerramento pelo supervisor\n'
