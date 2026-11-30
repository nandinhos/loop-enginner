#!/usr/bin/env bash
# Limite de cota (429) com provider unico: detectado pela frase do provider,
# reset relativo ("Resets in 118h44m9s") vira horario; reset alem do teto
# para o run na hora com exit 4 (sem ciclos de correcao nem retomadas do
# supervisor); reset curto espera e repete a MESMA fase. Engine so mock.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

BIN="$TMP/bin"
mkdir -p "$BIN"
cat > "$BIN/agy" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
for arg in "$@"; do
  if [ "$arg" = "--sandbox" ]; then printf 'TASK 1: DONE\n'; exit 0; fi
done
n=0
[ -f "$MOCK_COUNT" ] && n="$(cat "$MOCK_COUNT")"
n=$((n + 1))
printf '%s\n' "$n" > "$MOCK_COUNT"
if [ "$n" -le "${MOCK_QUOTA_CALLS:-999}" ]; then
  printf 'error: Individual quota reached. Please upgrade your subscription to increase your limits. Resets in %s.\n' "$MOCK_RESET"
  printf 'AGY_ERROR: {"short_error":"RESOURCE_EXHAUSTED (code 429): Individual quota reached. Resets in %s.","status":"RESOURCE_EXHAUSTED","error_code":429,"code_kind":"http","retryable":true}\n' "$MOCK_RESET"
  exit 1
fi
printf 'LOOP-TASK 1 START\n'
printf 'ok\n' > feature.txt
printf 'LOOP-TASK 1 DONE\n'
MOCK
chmod +x "$BIN/agy"

init_repo() {
  mkdir -p "$1"
  git -C "$1" init -q -b main
  git -C "$1" config user.email t@example.invalid
  git -C "$1" config user.name t
  printf '## Phase 1: Entrega\n- [ ] Criar feature.txt\n' > "$1/PHASES.md"
  git -C "$1" add PHASES.md
  git -C "$1" commit -qm base
}

# a. deteccao: frase do agy reconhecida e reset relativo convertido
printf 'progresso\nerror: Individual quota reached. Please upgrade your subscription to increase your limits. Resets in 118h44m9s.\n' > "$TMP/agy.log"
out="$(LOG="$TMP/agy.log" LOOP_ENGINNER_LIB_ONLY=1 bash -c 'source "$1/lib/loop.sh"; load_adapter agy; ACTIVE_PROVIDER=agy; now=$(date +%s); e="$(detect_usage_limit "$LOG")" || exit 9; echo "$((e - now))"' _ "$ROOT")" \
  || fail "cota do agy nao detectada como limite (exit $?)"
[ "$out" -ge 427440 ] && [ "$out" -le 427455 ] || fail "reset relativo mal convertido: ${out}s (esperado ~427449)"
printf 'Resets in 2h 5m\n' > "$TMP/r2.log"
out="$(LOG="$TMP/r2.log" LOOP_ENGINNER_LIB_ONLY=1 bash -c 'source "$1/lib/loop.sh"; load_adapter agy; ACTIVE_PROVIDER=agy; printf "error: Individual quota reached.\n" >> "$LOG"; now=$(date +%s); e="$(detect_usage_limit "$LOG")"; echo "$((e - now))"' _ "$ROOT")"
[ "$out" -ge 7495 ] && [ "$out" -le 7505 ] || fail "reset relativo com espaco mal convertido: ${out}s"
printf 'ok: cota do agy detectada e reset relativo convertido\n'

# b. reset alem do teto: para na hora, exit 4, 1 chamada, sem retomada
R1="$TMP/r1"
init_repo "$R1"
rc=0
start=$(date +%s)
( cd "$R1" && PATH="$BIN:$PATH" MOCK_COUNT="$TMP/count1" MOCK_RESET=118h44m9s \
    bash "$ROOT/bin/loop-enginner" run --engine agy --no-verify --test-cmd 'test -s feature.txt' PHASES.md ) \
  > "$TMP/run1.log" 2>&1 || rc=$?
dur=$(( $(date +%s) - start ))
[ "$rc" -eq 4 ] || { cat "$TMP/run1.log"; fail "cota com reset distante nao saiu com exit 4 (exit $rc)"; }
[ "$(cat "$TMP/count1")" -eq 1 ] || { cat "$TMP/run1.log"; fail "provider chamado $(cat "$TMP/count1") vezes sob cota (esperado 1)"; }
! grep -q 'Ciclo de correcao' "$TMP/run1.log" || fail 'cota consumiu ciclos de correcao'
! grep -q 'Acionando retomada automatica' "$TMP/run1.log" || fail 'supervisor retomou sob cota'
grep -qE "Cota do provider '[a-z]+' esgotada" "$TMP/run1.log" || { cat "$TMP/run1.log"; fail 'parada por cota sem mensagem explicita'; }
grep -qE 'reset previsto para [0-9]{2}/[0-9]{2}' "$TMP/run1.log" || fail 'mensagem sem o horario do reset'
[ "$dur" -lt 60 ] || fail "parada por cota demorou ${dur}s"
printf 'ok: cota com reset distante para na hora (exit 4, 1 chamada, sem retomada)\n'

# b2. a instrucao dada ao operador funciona: depois do reset, resume conclui
( cd "$R1" && PATH="$BIN:$PATH" MOCK_COUNT="$TMP/count1" MOCK_RESET=118h44m9s MOCK_QUOTA_CALLS=1 \
    bash "$ROOT/bin/loop-enginner" resume ) > "$TMP/run1b.log" 2>&1 \
  || { cat "$TMP/run1b.log"; fail 'resume depois do reset falhou'; }
grep -q $'META\tstatus\tfinished' "$R1/.loop-enginner/state/run.tsv" || { cat "$TMP/run1b.log"; fail 'resume sem status finished'; }
[ -s "$R1/feature.txt" ] && [ "$(git -C "$R1" rev-list --count HEAD)" -eq 2 ] || fail 'resume nao concluiu a fase'
printf 'ok: resume depois do reset conclui a fase\n'

# d. cadeia de fallback inteira sem cota: tambem para com exit 4
cat > "$BIN/codex" <<'MOCK'
#!/usr/bin/env bash
cat > /dev/null
n=0; [ -f "$MOCK_COUNT_CODEX" ] && n="$(cat "$MOCK_COUNT_CODEX")"; printf '%s\n' "$((n + 1))" > "$MOCK_COUNT_CODEX"
printf 'error: Individual quota reached. Resets in 100h.\n'
exit 1
MOCK
chmod +x "$BIN/codex"
R3="$TMP/r3"
init_repo "$R3"
rc=0
( cd "$R3" && PATH="$BIN:$PATH" MOCK_COUNT="$TMP/count3" MOCK_COUNT_CODEX="$TMP/count3c" MOCK_RESET=118h44m9s \
    LOOP_ENGINNER_FALLBACK_CHAIN="codex agy" \
    bash "$ROOT/bin/loop-enginner" run --engine codex --no-verify --test-cmd 'test -s feature.txt' PHASES.md ) \
  > "$TMP/run3.log" 2>&1 || rc=$?
[ "$rc" -eq 4 ] || { cat "$TMP/run3.log"; fail "cadeia sem cota nao saiu com exit 4 (exit $rc)"; }
[ "$(cat "$TMP/count3c")" -eq 1 ] && [ "$(cat "$TMP/count3")" -eq 1 ] || fail "cadeia sem cota: codex $(cat "$TMP/count3c")x, agy $(cat "$TMP/count3")x (esperado 1 e 1)"
! grep -q 'Ciclo de correcao' "$TMP/run3.log" || fail 'cadeia sem cota consumiu ciclos de correcao'
! grep -q 'Acionando retomada automatica' "$TMP/run3.log" || fail 'supervisor retomou com a cadeia sem cota'
printf 'ok: cadeia de fallback sem cota para na hora (exit 4)\n'

# c. reset curto: espera e repete a MESMA fase, sem ciclo de correcao
R2="$TMP/r2"
init_repo "$R2"
( cd "$R2" && PATH="$BIN:$PATH" MOCK_COUNT="$TMP/count2" MOCK_RESET=0h0m1s MOCK_QUOTA_CALLS=1 \
    LOOP_ENGINNER_LIMIT_BUFFER=1 \
    bash "$ROOT/bin/loop-enginner" run --engine agy --no-verify --no-supervise --test-cmd 'test -s feature.txt' PHASES.md ) \
  > "$TMP/run2.log" 2>&1 || { cat "$TMP/run2.log"; fail 'run com reset curto falhou'; }
grep -q $'META\tstatus\tfinished' "$R2/.loop-enginner/state/run.tsv" || fail 'run com reset curto sem status finished'
[ "$(cat "$TMP/count2")" -eq 2 ] || fail "reset curto: $(cat "$TMP/count2") chamadas (esperado 2)"
! grep -q 'Ciclo de correcao' "$TMP/run2.log" || fail 'espera por reset consumiu ciclo de correcao'
printf 'ok: reset curto espera e repete a mesma fase\n'

# e. teto invalido e recusado no preflight (fail-closed, nunca desliga o teto)
R4="$TMP/r4"
init_repo "$R4"
rc=0
( cd "$R4" && PATH="$BIN:$PATH" MOCK_COUNT="$TMP/count4" MOCK_RESET=1h LOOP_ENGINNER_LIMIT_MAX_WAIT=6h \
    bash "$ROOT/bin/loop-enginner" run --engine agy --no-verify --no-supervise --test-cmd 'test -s feature.txt' PHASES.md ) \
  > "$TMP/run4.log" 2>&1 || rc=$?
[ "$rc" -ne 0 ] || fail 'LOOP_ENGINNER_LIMIT_MAX_WAIT invalido foi aceito'
grep -q 'LOOP_ENGINNER_LIMIT_MAX_WAIT' "$TMP/run4.log" || { cat "$TMP/run4.log"; fail 'recusa sem citar LOOP_ENGINNER_LIMIT_MAX_WAIT'; }
[ ! -e "$TMP/count4" ] || fail 'provider chamado com teto invalido'
printf 'ok: teto de espera invalido recusado antes do provider\n'
