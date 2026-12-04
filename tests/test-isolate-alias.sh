#!/usr/bin/env bash
# Prova a ligação do mountinfo à máscara de sockets com sandboxes irmãos.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=/dev/null
source "$ROOT/lib/isolate.sh"
require_isolation

# /var/tmp fica visível dentro da sessão, que tem /tmp privado.
vardir="$(mktemp -d /var/tmp/loop-enginner-alias.XXXXXX)"
alvo_pid=""
alias_pid=""
cleanup() {
  local pid
  for pid in "$alvo_pid" "$alias_pid"; do
    [ -n "$pid" ] || continue
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  done
  rm -rf "$vardir"
}
trap cleanup EXIT

mkdir -p "$vardir/alvo" "$vardir/alias"
git_init_repo "$vardir/repo"
alvo_sock="$vardir/alvo/s.sock"
alias_sock="$vardir/alias/s.sock"

daemon='import socket, sys
with socket.socket(socket.AF_UNIX) as server:
    server.bind(sys.argv[1])
    server.listen(8)
    print("PRONTO", flush=True)
    while True:
        client, _ = server.accept()
        with client:
            client.sendall(b"PONG")'

python3 -c "$daemon" "$alvo_sock" > "$vardir/alvo.pronto" &
alvo_pid=$!
bwrap --die-with-parent --unshare-net --ro-bind / / --dev /dev --proc /proc \
  --bind "$vardir" "$vardir" python3 -c "$daemon" "$alias_sock" > "$vardir/alias.pronto" &
alias_pid=$!

for _ in $(seq 100); do
  [ -s "$vardir/alvo.pronto" ] && [ -s "$vardir/alias.pronto" ] && break
  sleep 0.1
done
[ -s "$vardir/alvo.pronto" ] && [ -s "$vardir/alias.pronto" ] || fail 'daemons de teste não ficaram prontos'
grep -qF -- "$alvo_sock" /proc/net/unix || fail 'controle: socket alvo ausente em /proc/net/unix'
! grep -qF -- "$alias_sock" /proc/net/unix || fail 'controle: socket alias apareceu em /proc/net/unix'

sonda='import socket, sys
with socket.socket(socket.AF_UNIX) as client:
    client.settimeout(2)
    try:
        client.connect(sys.argv[1])
    except ConnectionRefusedError:
        print("BLOQUEADO")
    else:
        print(client.recv(4).decode())'
[ "$(python3 -c "$sonda" "$alias_sock")" = PONG ] || fail 'controle: socket alias não respondeu no host'

# O alias só é descoberto pela montagem sintética, pois o caminho não é
# exportado e o daemon está em outro namespace de rede.
printf '%s\n' \
  "1 0 0:50 / $vardir rw - tmpfs tmpfs rw" \
  "2 1 0:50 /alvo $vardir/alias rw - tmpfs tmpfs rw" > "$vardir/mountinfo"
_ISOLATE_MOUNTINFO="$vardir/mountinfo"
isolate_args impl "$vardir/repo" || fail 'não foi possível montar os argumentos da sessão isolada'
out="$(bwrap "${ISOLATE_ARGS[@]}" python3 -c "$sonda" "$alias_sock")" || fail 'sonda do alias falhou no sandbox'
[ "$out" = BLOQUEADO ] || fail "alias continuou acessível no sandbox (resposta: $out)"
printf 'ok: alias de socket descoberto pelo mountinfo fica mascarado\n'
