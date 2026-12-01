#!/usr/bin/env bash
# lib/isolate.sh: a sessao isolada nao alcanca sockets de arquivo do host.
# O bind de / e somente leitura, mas connect() num socket nao e escrita: um
# daemon do host (Docker, D-Bus, interop do WSL, IPC do editor) executaria
# a pedido da sessao, fora do sandbox. Os diretorios de runtime ficam
# mascarados e as variaveis que apontam para sockets saem do ambiente; o
# resolv.conf continua legivel (o provider precisa de DNS).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
# fora de /tmp: o /tmp da sessao ja e privado e esconderia o socket de teste
RUNDIR="$(mktemp -d "$HOME/.loop-enginner-sock-test.XXXXXX")"
SRV=""
trap '[ -z "$SRV" ] || kill "$SRV" 2>/dev/null; rm -rf "$TMP" "$RUNDIR"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# shellcheck source=/dev/null
source "$ROOT/lib/isolate.sh"

if ! isolate_check >/dev/null 2>&1; then
  if [ "${CI_REQUIRE_BWRAP:-0}" = 1 ]; then
    printf 'FALHOU: isolamento obrigatorio indisponivel (%s)\n' "$(isolate_check 2>&1 | head -1)" >&2
    exit 1
  fi
  printf 'PULADO: bwrap indisponivel ou user namespace bloqueado (%s)\n' "$(isolate_check 2>&1 | head -1)"
  exit 0
fi
command -v python3 >/dev/null || fail 'python3 ausente (necessario para criar o socket de teste)'

REPO="$TMP/repo"
mkdir -p "$REPO/.loop-enginner"
git -C "$REPO" init -q

# socket de controle: um "daemon" do host que responde PONG
SOCK="$RUNDIR/daemon.sock"
python3 - "$SOCK" <<'PY' &
import socket, sys
s = socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.listen(8)
while True:
    c, _ = s.accept(); c.sendall(b"PONG"); c.close()
PY
SRV=$!
for _ in $(seq 50); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ -S "$SOCK" ] || fail 'socket de teste nao subiu'

sonda='import socket, sys
try:
    s = socket.socket(socket.AF_UNIX); s.settimeout(2); s.connect(sys.argv[1]); print(s.recv(4).decode())
except OSError as e:
    print("BLOQUEADO", type(e).__name__)'

# controle: fora do sandbox o socket responde (senao o teste nao prova nada)
[ "$(python3 -c "$sonda" "$SOCK")" = PONG ] || fail 'controle: socket de teste nao respondeu no host'

for mode in impl verify; do
  # o loop monta os argumentos e chama o bwrap no mesmo ambiente
  XDG_RUNTIME_DIR="$RUNDIR" isolate_args "$mode" "$REPO"
  out="$(XDG_RUNTIME_DIR="$RUNDIR" DOCKER_HOST="unix://$SOCK" \
         DBUS_SESSION_BUS_ADDRESS="unix:path=$SOCK" SSH_AUTH_SOCK="$SOCK" \
         bwrap "${ISOLATE_ARGS[@]}" bash -c '
    python3 -c "$1" "$2"
    printf "env:"; for v in DOCKER_HOST DBUS_SESSION_BUS_ADDRESS SSH_AUTH_SOCK; do [ -z "${!v:-}" ] || printf " %s" "$v"; done; echo
    printf "run:%s\n" "$(find /run /var/run -type s 2>/dev/null | head -3 | tr "\n" " ")"
    cat /etc/resolv.conf 2>/dev/null | sha256sum | cut -d" " -f1
  ' _ "$sonda" "$SOCK" 2>&1)" || fail "$mode: sessao falhou: $out"

  # 1. o socket do diretorio de runtime nao responde de dentro
  grep -q PONG <<< "$out" && fail "$mode: sessao alcancou o socket de runtime do host: $out"
  grep -q BLOQUEADO <<< "$out" || fail "$mode: sonda sem resultado: $out"
  # 2. variaveis que apontam para sockets saem do ambiente
  grep -qx 'env:' <<< "$out" || fail "$mode: variaveis de socket vazaram: $(grep '^env:' <<< "$out")"
  # 3. nenhum socket do host em /run ou /var/run
  grep -qx 'run:' <<< "$out" || fail "$mode: sockets do host visiveis: $(grep '^run:' <<< "$out")"
  # 4. o DNS continua: resolv.conf igual ao do host
  [ "$(tail -1 <<< "$out")" = "$(sha256sum < /etc/resolv.conf | cut -d' ' -f1)" ] \
    || fail "$mode: resolv.conf diferente ou ilegivel dentro da sessao"
done

printf 'ok: sessao isolada nao alcanca sockets do host e mantem o resolv.conf\n'
