#!/usr/bin/env bash
# Gate 3: o prompt do verificador traz o caminho absoluto do log do gate 2 do
# ciclo corrente. O log fica em .loop-enginner/, que o install poe no
# .git/info/exclude, e buscas com ripgrep (rg --files, mesmo com --hidden) nao
# o listam. Sem o caminho, um verificador que so le o que acha nao confirma
# "a suite passa": no run real 2 do debug no clone do spadaer (2026-12-09), o
# verificador do Claude respondeu "Nao havia log da fase" com o gate 2 verde.
# O verificador mock daqui so acha o log pelo caminho dado no prompt.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
BIN="$TMP/bin"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
mkdir -p "$BIN"

cat > "$BIN/codex" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
prompt="$(cat)"
case "$prompt" in
  LOOP_ENGINNER_VERIFY*)
    linha="$(printf '%s\n' "$prompt" | grep -m1 -F 'Log de testes desta fase' || true)"
    caminho="$(printf '%s\n' "$linha" | sed -n 's/^[^`]*`\(\/[^`]*\)`.*$/\1/p')"
    printf '%s\n' "${caminho:-<nenhum>}" >> "$MOCK_VERIFY_PATHS"
    if [ -n "$caminho" ] && [ -f "$caminho" ] &&
       [ "$(tail -n 1 "$caminho")" = 'LOOP-ENGINNER-GATE2 exit=0' ]; then
      printf 'TASK 1: DONE\n'
    else
      printf 'TASK 1: INCOMPLETE — log do gate 2 nao encontrado\n'
    fi
    ;;
  *)
    printf 'LOOP-TASK 1 START\n'
    printf 'linha\n' >> feature.txt
    printf 'LOOP-TASK 1 DONE\n'
    ;;
esac
MOCK
chmod +x "$BIN/codex"

# O teste falha so na primeira chamada: o ciclo 2 tem log novo, e o do ciclo 1
# termina em exit=1.
cat > "$TMP/teste-instavel.sh" <<'T'
#!/usr/bin/env bash
c="$(dirname "$0")/contador"
n="$(cat "$c" 2>/dev/null || printf 0)"
printf '%s\n' "$((n + 1))" > "$c"
[ "$n" -ge 1 ]
T
chmod +x "$TMP/teste-instavel.sh"

roda() {
  local nome="$1" test_cmd="$2" ciclos="$3" repo="$TMP/$1"
  git_init_repo "$repo"
  printf '%s\n' '## Phase 1: Criar feature.txt' '' \
    '- [ ] feature.txt existe e a suite do projeto passa' > "$repo/PHASES.md"
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm 'plano de teste'
  : > "$TMP/$nome.caminhos"
  (cd "$repo" &&
    MOCK_VERIFY_PATHS="$TMP/$nome.caminhos" LOOP_ENGINNER_VERIFY=always \
    LOOP_ENGINNER_FALLBACK_CHAIN='' PATH="$BIN:$PATH" \
    bash "$CLI" run --engine codex --no-supervise --test-cmd "$test_cmd" \
      --max-cycles "$ciclos" --debug-rounds 0 PHASES.md) > "$TMP/$nome.log" 2>&1 ||
    { cat "$TMP/$nome.log"; cat "$TMP/$nome.caminhos"; fail "$nome: run saiu != 0"; }
  grep -q $'META\tstatus\tfinished' "$repo/.loop-enginner/state/run.tsv" ||
    fail "$nome: run.tsv sem status=finished"
}

roda um-ciclo true 1
[ "$(wc -l < "$TMP/um-ciclo.caminhos")" = 1 ] || fail 'um-ciclo: esperado 1 verify'
caminho="$(cat "$TMP/um-ciclo.caminhos")"
case "$caminho" in
  "$TMP/um-ciclo/.loop-enginner/logs/"*/phase-01.test-1.log) ;;
  *) fail "um-ciclo: caminho do log inesperado no prompt: $caminho" ;;
esac
printf 'ok: verificador recebe o caminho absoluto do log do gate 2 do ciclo 1\n'

roda dois-ciclos "bash $TMP/teste-instavel.sh" 2
[ "$(wc -l < "$TMP/dois-ciclos.caminhos")" = 1 ] || fail 'dois-ciclos: esperado 1 verify'
caminho="$(cat "$TMP/dois-ciclos.caminhos")"
case "$caminho" in
  "$TMP/dois-ciclos/.loop-enginner/logs/"*/phase-01.test-2.log) ;;
  *) fail "dois-ciclos: caminho do log inesperado no prompt: $caminho" ;;
esac
[ "$(tail -n 1 "${caminho%-2.log}-1.log")" = 'LOOP-ENGINNER-GATE2 exit=1' ] ||
  fail 'dois-ciclos: o log do ciclo 1 deveria terminar em exit=1'
printf 'ok: no ciclo 2 o caminho aponta para o log do gate 2 do ciclo 2\n'

# Controle negativo: sem log do gate 2 (gate 2 sem comando), o prompt nao
# aponta para arquivo que nao existe e diz que nao ha log.
(
  cd "$TMP"
  LOOP_ENGINNER_LIB_ONLY=1 source "$ROOT/lib/loop.sh"
  . "$ROOT/tests/lib.sh"
  PHASES_DIR="$TMP/fases" PROMPT_DIR="$TMP/prompts" LOG_DIR=".loop-enginner/logs/r/r"
  mkdir -p "$PHASES_DIR" "$PROMPT_DIR" "$LOG_DIR"
  printf '%s\n' '## Phase 1: X' '- [ ] a suite passa' > "$PHASES_DIR/phase-01.md"
  arquivo="$(build_verify_prompt phase-01.md 1)"
  if grep -F 'test-1.log' "$arquivo"; then fail 'sem log, o prompt cita um caminho de log'; fi
  grep -Fq 'Nao ha log de testes desta fase' "$arquivo" ||
    fail 'sem log, o prompt nao diz que nao ha log'
)
printf 'ok: sem log do gate 2, o prompt nao cita caminho\n'
