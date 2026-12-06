#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=/dev/null
source "$ROOT/lib/isolate.sh"
require_isolation
command -v python3 >/dev/null || fail 'python3 ausente'

home="$(cd "$HOME" && pwd -P)"
dir="$(mktemp -d "$home/.teste-socket.XXXXXX")"
daemon_pid=""
cleanup() {
  local pattern
  if [ -n "$daemon_pid" ]; then
    kill "$daemon_pid" 2>/dev/null || true
    pattern="$(sed 's/[][\\.^$*+?(){}|]/\\&/g' <<< "$dir")"
    pkill -KILL -f -- "$pattern" || true
    wait "$daemon_pid" 2>/dev/null || true
  fi
  rm -rf -- "$dir"
}
trap cleanup EXIT

git_init_repo "$dir/repo"
sock="$dir/s.sock"
python3 - "$sock" > "$dir/pronto" <<'PY' &
import socket
import sys

with socket.socket(socket.AF_UNIX) as server:
    server.bind(sys.argv[1])
    server.listen()
    print("PRONTO", flush=True)
    while True:
        client, _ = server.accept()
        with client:
            client.sendall(b"PONG")
PY
daemon_pid=$!

for _ in $(seq 100); do
  [ -s "$dir/pronto" ] && break
  sleep 0.1
done
[ -s "$dir/pronto" ] || fail 'daemon de teste não ficou pronto'

sonda='import socket, sys
with socket.socket(socket.AF_UNIX) as client:
    client.settimeout(2)
    try:
        client.connect(sys.argv[1])
    except ConnectionRefusedError:
        print("BLOQUEADO")
    else:
        print(client.recv(4).decode())'

isolate_args impl "$dir/repo" || fail 'não foi possível preparar a sessão isolada'
out="$(bwrap "${ISOLATE_ARGS[@]}" python3 -c "$sonda" "$sock")" || fail 'sonda falhou no sandbox'
[ "$(python3 -c "$sonda" "$sock")" = PONG ] || fail 'controle: socket da HOME não respondeu no host'
[ "$out" = BLOQUEADO ] || fail "socket da HOME continuou acessível no sandbox (resposta: $out)"
printf 'ok: socket vivo sob a HOME responde no host e fica mascarado no sandbox\n'
