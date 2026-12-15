#!/usr/bin/env bash
# Tolerancia do supervisor entre TERM e KILL e retomada recusada no preflight.
# Ao detectar trava, o supervisor manda TERM, e o on_exit do loop grava o
# checkpoint da sessao (recovery_fingerprint, via git). Um KILL antes disso
# deixa a sessao sem checkpoint, e a retomada recusa (fail-closed). O
# supervisor tem que esperar o on_exit e, se a retomada for recusada mesmo
# assim, encerrar com recovery_required e relatorio, sem apagar o registro.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

BIN="$TMP/bin"
mkdir -p "$BIN"
REAL_GIT="$(command -v git)"
# read -t num FIFO sem escritor espera sem processo filho.
mkfifo "$TMP/fifo"

# Provider que trava na primeira tentativa, depois de sujar a arvore, e
# entrega na retomada. A marca libera o atraso do git falso.
cat > "$BIN/codex" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
cat > /dev/null
if [ ! -f "$MOCK_FLAG" ]; then
  : > "$MOCK_FLAG"
  printf 'parcial\n' > parcial.txt
  : > "$MOCK_FP_MARK"
  sleep 60
  exit 1
fi
printf 'ok\n' > ok.txt
exit 0
MOCK
chmod +x "$BIN/codex"

# git falso: atrasa uma vez o git status do recovery_fingerprint depois que o
# provider travou. O primeiro fingerprint depois disso e o do on_exit, como
# um checkpoint lento num repo grande ou numa maquina carregada.
cat > "$BIN/git" <<'MOCK'
#!/usr/bin/env bash
if [ -e "${MOCK_FP_MARK:-/nao-existe}" ] && [ "$*" = "status --porcelain=v1 -z --untracked-files=all" ]; then
  rm -f "$MOCK_FP_MARK"
  read -r -t "$MOCK_FP_DELAY" _ <> "$MOCK_FIFO" || true
fi
exec "$MOCK_REAL_GIT" "$@"
MOCK
chmod +x "$BIN/git"

init_repo() {
  local dir="$1"
  git_init_repo "$dir"
  printf '%s\n' "# Plano" "## Phase 1: Entrega" "- [ ] Criar ok.txt" > "$dir/PHASES.md"
  git -C "$dir" add PHASES.md
  git -C "$dir" commit -qm "plano inicial"
}

# Roda o loop supervisionado com o checkpoint do on_exit atrasado.
# Uso: roda_lento <repo> <atraso do checkpoint> [VAR=valor...]
roda_lento() {
  local repo="$1" atraso="$2"
  shift 2
  (
    cd "$repo"
    env MOCK_FLAG="$repo.flag" MOCK_FP_MARK="$repo.mark" MOCK_FIFO="$TMP/fifo" \
      MOCK_FP_DELAY="$atraso" MOCK_REAL_GIT="$REAL_GIT" \
      LOOP_ENGINNER_SUPERVISOR_STALL_TIMEOUT=6 \
      LOOP_ENGINNER_SUPERVISOR_INTERVAL=1 \
      PATH="$BIN:$PATH" "$@" \
      bash "$CLI" run --engine codex --max-cycles 1 --no-verify --test-cmd "test -f ok.txt" PHASES.md
  ) > "$repo.log" 2>&1
}

meta() { awk -F'\t' -v k="$2" '$1=="META" && $2==k {print $3}' "$1/.loop-enginner/state/recovery.tsv"; }

# 1. Checkpoint de 3s no on_exit: o supervisor espera, o checkpoint fica
# gravado e a retomada conclui a fase.
REPO1="$TMP/repo-1"
init_repo "$REPO1"
roda_lento "$REPO1" 3 || { cat "$REPO1.log"; fail "cenario 1: retomada nao concluiu com checkpoint lento"; }
[ ! -e "$REPO1.mark" ] || fail "cenario 1: o atraso do checkpoint nao foi aplicado"
[ -f "$REPO1/ok.txt" ] || fail "cenario 1: ok.txt ausente"
[ ! -e "$REPO1/parcial.txt" ] || fail "cenario 1: parcial.txt nao limpo pela retomada"
[ "$(meta "$REPO1" supervisor_state)" = finished ] || fail "cenario 1: supervisor_state != finished"
[ "$(meta "$REPO1" retries_used)" = 1 ] || fail "cenario 1: retries_used != 1"
printf 'ok: supervisor espera o checkpoint do on_exit antes do KILL e a retomada conclui\n'

# 2. Tolerancia de 1s e checkpoint de 4s: o KILL corta o on_exit, a
# retomada recusa a sessao sem checkpoint e o supervisor encerra com registro.
REPO2="$TMP/repo-2"
init_repo "$REPO2"
if roda_lento "$REPO2" 4 LOOP_ENGINNER_SUPERVISOR_TERM_GRACE=1; then
  fail "cenario 2: run deveria falhar com a retomada recusada"
fi
grep -q 'Sessao sem checkpoint completo' "$REPO2.log" \
  || { cat "$REPO2.log"; fail "cenario 2: retomada nao foi recusada pela sessao sem checkpoint"; }
[ -f "$REPO2/.loop-enginner/state/recovery.tsv" ] || fail "cenario 2: recovery.tsv apagado"
[ "$(meta "$REPO2" supervisor_state)" = recovery_required ] || fail "cenario 2: supervisor_state != recovery_required"
[ "$(meta "$REPO2" retries_used)" = 1 ] || fail "cenario 2: retries_used != 1"
meta "$REPO2" last_action | grep -q 'recusada' || fail "cenario 2: last_action nao diz que a retomada foi recusada"
[ -f "$REPO2/.loop-enginner/state/report.md" ] || fail "cenario 2: report.md ausente"
[ -f "$REPO2/parcial.txt" ] || fail "cenario 2: parcial.txt descartado apesar da recusa fail-closed"
printf 'ok: retomada recusada no preflight encerra com recovery_required e relatorio\n'

# 3. Valor invalido da tolerancia e recusado antes de rodar.
REPO3="$TMP/repo-3"
init_repo "$REPO3"
for v in abc 0; do
  if roda_lento "$REPO3" 0 LOOP_ENGINNER_SUPERVISOR_TERM_GRACE="$v"; then
    fail "cenario 3: LOOP_ENGINNER_SUPERVISOR_TERM_GRACE=$v aceito"
  fi
  grep -q 'LOOP_ENGINNER_SUPERVISOR_TERM_GRACE invalido' "$REPO3.log" \
    || { cat "$REPO3.log"; fail "cenario 3: sem mensagem para LOOP_ENGINNER_SUPERVISOR_TERM_GRACE=$v"; }
  [ ! -e "$REPO3.flag" ] || fail "cenario 3: provider rodou com LOOP_ENGINNER_SUPERVISOR_TERM_GRACE=$v"
done
printf 'ok: LOOP_ENGINNER_SUPERVISOR_TERM_GRACE invalido e recusado\n'
