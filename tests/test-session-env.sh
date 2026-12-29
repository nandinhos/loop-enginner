#!/usr/bin/env bash
# Lancado de dentro de uma sessao do Claude Code, o loop nao repassa a ninguem
# as variaveis que descrevem essa sessao (id, pid, esforco, caixa de mensagens
# e o token dela): sessoes dos quatro providers, gate 2, hook do loop, hook do
# supervisor e hook de git do projeto. O que o usuario configura continua
# passando, e um nome desconhecido tambem: a remocao e por nome documentado.
# Mocks no PATH, nunca engine real. So os nomes sao gravados, nunca os valores.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
# fora do /tmp, da $HOME e dos diretorios de runtime: nenhuma mascara cobre
VARDIR="$(mktemp -d /var/tmp/loop-enginner-session-env.XXXXXX)"
SRV=""
trap '[ -z "$SRV" ] || kill "$SRV" 2>/dev/null || true; rm -rf "$VARDIR"; [ -n "${KEEP_TMP:-}" ] || rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset

saidas=(CLAUDECODE CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION
  CLAUDE_CODE_BRIDGE_SESSION_ID CLAUDE_CODE_MESSAGING_SOCKET
  CLAUDE_CODE_MESSAGING_TOKEN CLAUDE_EFFORT CLAUDE_PID)
entradas=(CLAUDE_CONFIG_DIR CLAUDE_CODE_TMPDIR CLAUDE_CODE_DESCONHECIDA)
mkdir -p "$TMP/bin" "$TMP/claude-cfg" "$TMP/claude-tmp" "$TMP/codex-home"
for v in "${saidas[@]}"; do export "$v=sentinela"; done
export CLAUDE_CONFIG_DIR="$TMP/claude-cfg" CLAUDE_CODE_TMPDIR="$TMP/claude-tmp" CLAUDE_CODE_DESCONHECIDA=1
export CODEX_HOME="$TMP/codex-home"

# observa NOME: grava os nomes CLAUDE* que chegaram a quem chamou.
cat > "$TMP/bin/observa" <<'MOCK'
#!/usr/bin/env bash
env | cut -d= -f1 | grep '^CLAUDE' | sort > "$OBS/$1"
MOCK
cat > "$TMP/bin/provider" <<'MOCK'
#!/usr/bin/env bash
mode=impl
for a in "$@"; do case "$a" in --tools|read-only|plan) mode=verify ;; esac; done
observa "$mode"
case "${0##*/}" in codex|opencode) cat > /dev/null ;; esac
[ "$mode" = verify ] || printf 'ok\n' > result.txt
[ "${0##*/}" = claude ] || printf 'LOOP-TASK 1 DONE\nTASK 1: DONE\n'
[ "${0##*/}" != claude ] || printf '%s\n' '{"type":"result","is_error":false,"result":"TASK 1: DONE"}'
MOCK
printf '#!/usr/bin/env bash\nobserva "hook-$1"\n' > "$TMP/bin/hook"
chmod +x "$TMP/bin/"*
for p in codex claude agy opencode; do ln -s provider "$TMP/bin/$p"; done

# roda NOME ENGINE TEST_CMD ENTRADA [args...]: 1 fase pela entrada pedida.
roda() {
  local nome="$1" engine="$2" test_cmd="$3" entrada="$4"; shift 4
  local repo="$TMP/repo-$nome" rc=0
  local -a cmd=(bash "$ROOT/${entrada%%:*}")
  case "$entrada" in *:*) cmd+=("${entrada#*:}") ;; bin/*) cmd+=(run) ;; esac
  git_init_repo "$repo"
  printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$repo/PHASES.md"
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm base
  printf '#!/bin/sh\nobserva git-hook\n' > "$repo/.git/hooks/pre-commit"
  chmod +x "$repo/.git/hooks/pre-commit"
  mkdir -p "${OBS:=$TMP/obs-$nome}"
  ( cd "$repo"
    OBS="$OBS" LOOP_ENGINNER_HOOK="$TMP/bin/hook" PATH="$TMP/bin:/usr/bin:/bin" \
      "${cmd[@]}" --engine "$engine" --max-cycles 1 --debug-rounds 0 \
      --test-cmd "$test_cmd" "$@" PHASES.md ) > "$TMP/run-$nome.log" 2>&1 || rc=$?
  return "$rc"
}
# confere NOME OBSERVADOR...: cada um existe, sem as saidas e com as entradas.
confere() {
  local nome="$1" o v; shift
  for o in "$@"; do
    [ -f "$OBS/$o" ] || { cat "$TMP/run-$nome.log"; fail "$nome: $o nao rodou"; }
    for v in "${saidas[@]}"; do ! grep -qx "$v" "$OBS/$o" || erros+=("$nome: $o herdou $v"); done
    for v in "${entradas[@]}"; do grep -qx "$v" "$OBS/$o" || erros+=("$nome: $o perdeu $v"); done
  done
}
fecha() { [ "${#erros[@]}" -eq 0 ] || { printf '%s\n' "${erros[@]}" >&2; fail "$1"; }; }
erros=()

# 1. Os quatro providers, por cada uma das entradas que lancam processos.
while read -r engine entrada extra; do
  unset OBS
  # shellcheck disable=SC2086
  roda "$engine" "$engine" 'observa gate2 && test -s result.txt' "$entrada" $extra \
    || { cat "$TMP/run-$engine.log"; fail "run $engine falhou"; }
  confere "$engine" impl verify gate2 git-hook hook-run_start hook-phase_done hook-run_end
done <<'CASOS'
codex bin/loop-enginner --no-supervise
claude lib/loop.sh
agy lib/supervisor.sh
opencode bin/loop-enginner
CASOS
fecha 'o loop repassou variaveis da sessao que o lancou'
printf 'ok: sessoes dos quatro providers, gate 2 e hooks sem as variaveis da sessao que lancou\n'

# 2. O hook do supervisor sai de outro processo, depois do loop.
unset OBS
! roda supervisor codex false lib/supervisor.sh || fail 'gate 2 vermelho terminou com sucesso'
confere supervisor hook-supervisor_stop
fecha 'o supervisor repassou variaveis da sessao que o lancou'
printf 'ok: hook do supervisor sem as variaveis da sessao que lancou\n'

# 3. Sob --isolate, o bwrap herda o ambiente do loop. O que a sessao e o gate 2
#    gravam fica no worktree.
# shellcheck source=lib/isolate.sh
source "$ROOT/lib/isolate.sh"
require_isolation compartilhada
OBS="$TMP/repo-isolado/obs"
roda isolado codex 'observa gate2 && test -s result.txt' lib/loop.sh --isolate --no-verify \
  || { cat "$TMP/run-isolado.log"; fail 'run isolado falhou'; }
confere isolado impl gate2
fecha 'o sandbox recebeu variaveis da sessao que lancou o loop'
printf 'ok: --isolate sem as variaveis da sessao que lancou\n'

# 4. A variavel some para os processos, mas o --isolate ainda precisa dela: um
#    socket que escuta em outro network namespace nao esta em /proc/net/unix, e
#    so ela o revela para a mascara. Vale pelos caminhos que chegam ao loop.
SOCK="$VARDIR/caixa.sock"
bwrap --die-with-parent --unshare-pid --unshare-net --ro-bind / / --dev /dev --proc /proc \
  --bind "$VARDIR" "$VARDIR" python3 -c 'import socket, sys
s = socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.listen(8)
while True:
    c, _ = s.accept(); c.sendall(b"PONG"); c.close()' "$SOCK" &
SRV=$!
cat > "$TMP/bin/sonda" <<'MOCK'
#!/usr/bin/env python3
import socket, sys
try:
    s = socket.socket(socket.AF_UNIX); s.settimeout(5); s.connect(sys.argv[1]); print(s.recv(4).decode())
except OSError:
    print("BLOQUEADO")
MOCK
chmod +x "$TMP/bin/sonda"
for _ in $(seq 100); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ "$("$TMP/bin/sonda" "$SOCK")" = PONG ] || fail 'controle: o socket nao respondeu no host'
! grep -qF "$SOCK" /proc/net/unix || fail 'controle: socket listado em /proc/net/unix (o caso nao prova nada)'
export CLAUDE_CODE_MESSAGING_SOCKET="$SOCK"
while read -r nome entrada extra; do
  OBS="$TMP/repo-$nome/obs"
  # shellcheck disable=SC2086
  roda "$nome" codex "observa gate2 && sonda $SOCK > obs/sonda" "$entrada" --isolate --no-verify $extra \
    || { cat "$TMP/run-$nome.log"; fail "run $nome falhou"; }
  confere "$nome" impl gate2
  [ "$(cat "$OBS/sonda")" = BLOQUEADO ] || erros+=("$nome: o gate 2 isolado alcancou o socket de quem lancou")
done <<'CASOS'
socket-loop lib/loop.sh
socket-supervisor lib/supervisor.sh
socket-cli bin/loop-enginner
socket-cli-direto bin/loop-enginner --no-supervise
socket-supervise bin/loop-enginner:supervise
CASOS
fecha 'o --isolate perdeu o socket da sessao que lancou'
printf 'ok: --isolate ainda mascara o socket da sessao que lancou, sem repassar a variavel\n'
