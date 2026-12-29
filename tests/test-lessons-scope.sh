#!/usr/bin/env bash
# Licoes da fase: valem so para o run que as gravou (e para a sua retomada), e
# a causa atual aparece uma unica vez em cada prompt.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
. "$ROOT/tests/lib.sh"
mkdir -p "$TMP/bin"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
printf 'x\n' >> "$MOCK_DIR/sessoes"
cat > "$MOCK_DIR/prompt-$(wc -l < "$MOCK_DIR/sessoes" | tr -d ' ')"
printf 'x\n' >> a.txt
MOCK
# Suite falsa: cada execucao reprova com uma causa numerada.
cat > "$TMP/suite.sh" <<'SUITE'
#!/usr/bin/env bash
printf 'x\n' >> "$MOCK_DIR/execucoes"
printf 'MARCA-%s\n' "$(wc -l < "$MOCK_DIR/execucoes" | tr -d ' ')"
exit 1
SUITE
chmod +x "$TMP/bin/codex"

init_case() {
  REPO="$TMP/$1"
  export MOCK_DIR="$TMP/$1.mock"
  LESSONS="$REPO/.loop-enginner/state/recovery/phase-01-lessons.md"
  mkdir -p "$MOCK_DIR"
  : > "$MOCK_DIR/sessoes"
  : > "$MOCK_DIR/execucoes"
  git_init_repo "$REPO"
  printf '## Phase 1: Entrega\n- [ ] a.txt existe\n' > "$REPO/PHASES.md"
  git -C "$REPO" add PHASES.md
  git -C "$REPO" commit -qm base
}

# run_case <ciclos> [opcoes]; a saida do run fica em $rc
run_case() {
  rc=0
  (cd "$REPO" && LOOP_ENGINNER_FALLBACK_CHAIN='' PATH="$TMP/bin:$PATH" \
    bash "$ROOT/bin/loop-enginner" run --engine codex --no-supervise --no-verify \
    --debug-rounds 0 --max-cycles "$1" --test-cmd "bash $TMP/suite.sh" "${@:2}" PHASES.md) \
    > "$REPO.log" 2>&1 || rc=$?
}

sessoes() {
  [ "$(wc -l < "$MOCK_DIR/sessoes")" -eq "$1" ] || { cat "$REPO.log"; fail "$REPO: esperadas $1 sessoes"; }
}

SECAO='### Licoes locais registradas desta fase'
secao() { sed -n "/^$SECAO/,\$p" "$MOCK_DIR/prompt-$1" | sed -n '/^```markdown$/,/^```$/p'; }
# uma_vez <prompt> <marca>: a causa aparece uma unica vez, fora das licoes.
uma_vez() {
  local n
  n="$(grep -cx " *$2" "$MOCK_DIR/prompt-$1" || true)"
  [ "$n" -eq 1 ] || { cat "$MOCK_DIR/prompt-$1"; fail "prompt $1: $2 apareceu $n vezes"; }
  case "$(secao "$1")" in *"$2"*) fail "prompt $1: $2 repetida nas licoes" ;; esac
}

init_case run-novo
mkdir -p "$(dirname "$LESSONS")"
printf '### Tentativa em 2000-01-01 00:00:00 (provider: codex | gate: gate 2)\n- Causa observada:\n  CAUSA DE OUTRO PLANO\n\n' > "$LESSONS"
run_case 3
[ "$rc" -ne 0 ] || fail 'suite vermelha liberou a fase'
sessoes 3
assert_not grep -q 'CAUSA DE OUTRO PLANO' "$MOCK_DIR"/prompt-*
assert_not grep -rq 'CAUSA DE OUTRO PLANO' "$REPO/.loop-enginner"
assert_not grep -q "^$SECAO" "$MOCK_DIR/prompt-1"
printf 'ok: run novo nao herda licao de outro plano\n'

uma_vez 2 MARCA-1
assert_not grep -q "^$SECAO" "$MOCK_DIR/prompt-2"
printf 'ok: no 2o ciclo a causa aparece uma vez e nao ha secao de licoes\n'

assert_contains "$(secao 3)" MARCA-1 'causa do 1o ciclo ausente das licoes'
uma_vez 3 MARCA-2
printf 'ok: no 3o ciclo as licoes trazem so as tentativas anteriores\n'

[ "$(grep -c '^### Tentativa em ' "$LESSONS")" -eq 3 ] || fail 'o registro das tentativas mudou'
for marca in MARCA-1 MARCA-2 MARCA-3; do assert grep -qx "  $marca" "$LESSONS"; done

run_case 1 --resume
sessoes 4
assert_contains "$(secao 4)" MARCA-1 'retomada perdeu a 1a tentativa'
assert_contains "$(secao 4)" MARCA-2 'retomada perdeu a 2a tentativa'
uma_vez 4 MARCA-3
[ "$(grep -c '^### Tentativa em ' "$LESSONS")" -eq 4 ] || fail 'a retomada zerou as licoes'
printf 'ok: retomada mantem as tentativas anteriores sem repetir a ultima causa\n'

init_case sem-zerar
mkdir -p "$LESSONS"
run_case 1
[ "$rc" -ne 0 ] || fail 'run seguiu sem conseguir zerar as licoes'
sessoes 0
assert_contains "$(cat "$REPO.log")" 'phase-01-lessons.md' 'erro nao cita o arquivo'
printf 'ok: arquivo que nao pode ser zerado para a fase antes do engine\n'
