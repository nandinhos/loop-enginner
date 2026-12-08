#!/usr/bin/env bash
# Saude do painel durante uma sessao: o loop grava pid e pid_start (inicio do
# processo em /proc/<pid>/stat), e o painel, do lado do host, reconhece o
# processo vivo pelo par e pelo cwd na raiz do repo. Antes, pid_start nunca
# era gravado e o painel mostrava "heartbeat parado" com o loop rodando.
# O run sai de uma subpasta, com o supervisor (default), para cobrir o cwd.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
REPO="$TMP/repo"
BIN="$TMP/bin"
. "$ROOT/tests/lib.sh"
mkdir -p "$REPO" "$BIN"

# Engine mock: no meio da sessao, desenha um frame do painel real.
cat > "$BIN/codex" <<'MOCK'
#!/usr/bin/env bash
cat >/dev/null
LOOP_ENGINNER_WATCH_COLS=120 LOOP_ENGINNER_WATCH_LINES=50 \
  bash "$HB_ROOT/lib/loop-watch.sh" --once --no-color "$PWD" > "$HB_FRAME" 2>&1 || true
printf 'implementado pelo mock\n' > feature.txt
exit 0
MOCK
chmod +x "$BIN/codex"

git_init_repo "$REPO"
mkdir -p "$REPO/sub"
printf 'manter\n' > "$REPO/sub/.keep"
cat > "$REPO/PHASES.md" <<'EOF'
# Plano de teste

## Phase 1: Criar feature.txt

- [ ] O arquivo feature.txt existe com uma linha de texto
EOF
git -C "$REPO" add PHASES.md sub/.keep
git -C "$REPO" commit -qm "plano de teste"

cd "$REPO/sub"
HB_ROOT="$ROOT" HB_FRAME="$TMP/frame.txt" PATH="$BIN:$PATH" \
  bash "$CLI" run --engine codex --no-verify --test-cmd true PHASES.md \
  > "$TMP/run.log" 2>&1 || { cat "$TMP/run.log"; fail "run saiu != 0"; }

[ -s "$TMP/frame.txt" ] || fail "o mock nao desenhou o frame do painel"
frame="$(cat "$TMP/frame.txt")"
assert_contains "$frame" 'Saúde: processo ativo' 'painel sem o processo do loop durante a sessao'
case "$frame" in *'heartbeat parado'*) fail "painel mostrou heartbeat parado com o loop rodando" ;; esac
grep -qE $'^META\tpid_start\t[0-9]+$' "$REPO/.loop-enginner/state/run.tsv" \
  || fail "run.tsv sem pid_start numerico"
printf 'ok: painel reconhece o processo do loop durante a sessao\n'
