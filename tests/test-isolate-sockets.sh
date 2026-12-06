#!/usr/bin/env bash
# lib/isolate.sh: a sessao isolada nao alcanca sockets de arquivo do host.
# O bind de / e somente leitura, mas connect() num socket nao e escrita: um
# daemon do host (Docker, D-Bus, interop do WSL, IPC do editor) executaria
# a pedido da sessao, fora do sandbox. Os diretorios de runtime ficam
# mascarados (symlink pelo destino real), os sockets avulsos que a sessao
# ainda veria fora da $HOME viram /dev/null e as variaveis que apontam para
# sockets saem do ambiente; o resolv.conf continua legivel (o provider
# precisa de DNS).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
# fora de /tmp: o /tmp da sessao ja e privado e esconderia o socket de teste
RUNDIR="$(mktemp -d "$HOME/.loop-enginner-sock-test.XXXXXX")"
# fora da $HOME, do /tmp e dos diretorios de runtime: nenhuma mascara cobre
VARDIR="$(mktemp -d /var/tmp/loop-enginner-sock-test.XXXXXX)"
SRV=""
SRV2=""
SRV3=""
SRV4=""
SRV5=""
SRV6=""
SRV7=""
SRV8=""
cleanup() {
  local pid dir pattern attempt status failed=0
  for pid in "$SRV" "$SRV2" "$SRV3" "$SRV4" "$SRV5" "$SRV6" "$SRV7" "$SRV8"; do
    [ -n "$pid" ] || continue
    kill "$pid" 2>/dev/null || true
  done

  # O daemon no namespace de rede pode sobreviver ao PID do bwrap.
  for dir in "$TMP" "$RUNDIR" "$VARDIR"; do
    # pkill e pgrep interpretam o padrão como expressão regular.
    pattern="$(sed 's/[][\\.^$*+?(){}|]/\\&/g' <<< "$dir")"
    if pkill -TERM -f -- "$pattern"; then
      sleep 0.1
    fi
    pkill -KILL -f -- "$pattern" || true

    for ((attempt = 0; attempt < 20; attempt++)); do
      status=0
      pgrep -f -- "$pattern" >/dev/null || status=$?
      [ "$status" -eq 0 ] || break
      sleep 0.05
    done
    case "$status" in
      0) printf 'FAIL: ainda há processos vivos com %s no comando após a limpeza\n' "$dir" >&2; failed=1 ;;
      1) ;;
      *) printf 'FAIL: não foi possível verificar os processos de %s (pgrep saiu com %s)\n' "$dir" "$status" >&2; failed=1 ;;
    esac
  done

  rm -rf "$TMP" "$RUNDIR" "$VARDIR"
  return "$failed"
}
trap cleanup EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

# shellcheck source=/dev/null
source "$ROOT/lib/isolate.sh"

require_isolation
command -v python3 >/dev/null || fail 'python3 ausente (necessario para criar o socket de teste)'

REPO="$TMP/repo"
mkdir -p "$REPO/.loop-enginner"
git -C "$REPO" init -q

# "daemon" do host que responde PONG no socket $1
daemon() {
  python3 - "$1" <<'PY' &
import socket, sys
s = socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.listen(8)
while True:
    c, _ = s.accept(); c.sendall(b"PONG"); c.close()
PY
}
SOCK="$RUNDIR/daemon.sock"
daemon "$SOCK"; SRV=$!
SOCK2="$VARDIR/daemon.sock"
daemon "$SOCK2"; SRV2=$!
for _ in $(seq 50); do [ -S "$SOCK" ] && [ -S "$SOCK2" ] && break; sleep 0.1; done
[ -S "$SOCK" ] && [ -S "$SOCK2" ] || fail 'sockets de teste nao subiram'

sonda='import socket, sys
try:
    s = socket.socket(socket.AF_UNIX); s.settimeout(2); s.connect(sys.argv[1]); print(s.recv(4).decode())
except OSError as e:
    print("BLOQUEADO", type(e).__name__)'

# controle: fora do sandbox o socket responde (senao o teste nao prova nada)
[ "$(python3 -c "$sonda" "$SOCK")" = PONG ] || fail 'controle: socket de teste nao respondeu no host'
[ "$(python3 -c "$sonda" "$SOCK2")" = PONG ] || fail 'controle: socket em /var/tmp nao respondeu no host'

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

# sonda <socket> [VAR=valor...]: monta os argumentos e conecta de dentro
# (modo impl; SONDA_MODO=verify troca)
sonda_em() {
  local s="$1"; shift
  env "$@" bash -c '
    source "$1/lib/isolate.sh"; isolate_args "$5" "$2" || exit 9
    bwrap "${ISOLATE_ARGS[@]}" python3 -c "$3" "$4"
  ' _ "$ROOT" "$REPO" "$sonda" "$s" "${SONDA_MODO:-impl}" 2>&1
}

# 5. diretorio de runtime que e symlink: mascara o destino real, nao pula
ln -s "$RUNDIR" "$TMP/runtime-link"
out="$(sonda_em "$SOCK" XDG_RUNTIME_DIR="$TMP/runtime-link")" || fail "symlink: sessao falhou: $out"
grep -q BLOQUEADO <<< "$out" || fail "XDG_RUNTIME_DIR symlink deixou o socket alcancavel: $out"

# 6. socket fora da $HOME, do /tmp e dos diretorios de runtime, sem variavel
out="$(sonda_em "$SOCK2" XDG_RUNTIME_DIR="$TMP/vazio-inexistente")" || fail "/var/tmp: sessao falhou: $out"
grep -q BLOQUEADO <<< "$out" || fail "socket em /var/tmp alcancavel de dentro: $out"
# 6b. o mesmo socket so pela variavel (DOCKER_HOST) continua bloqueado
out="$(sonda_em "$SOCK2" DOCKER_HOST="unix://$SOCK2")" || fail "DOCKER_HOST: sessao falhou: $out"
grep -q BLOQUEADO <<< "$out" || fail "socket do DOCKER_HOST alcancavel de dentro: $out"
# 6c. diretorio de /tmp no PATH volta ao sandbox (remontado): o socket nele nao
[[ "$TMP" = /tmp/* ]] || fail "TMP fora de /tmp ($TMP): o caso 6c nao prova nada"
mkdir -p "$TMP/pathbin"
SOCK3="$TMP/pathbin/daemon.sock"
daemon "$SOCK3"; SRV3=$!
for _ in $(seq 50); do [ -S "$SOCK3" ] && break; sleep 0.1; done
[ "$(python3 -c "$sonda" "$SOCK3")" = PONG ] || fail 'controle: socket no PATH em /tmp nao respondeu no host'
out="$(sonda_em "$SOCK3" PATH="$TMP/pathbin:$PATH")" || fail "PATH em /tmp: sessao falhou: $out"
grep -q BLOQUEADO <<< "$out" || fail "socket em diretorio do PATH sob /tmp alcancavel de dentro: $out"
# 6g. o mesmo diretorio escrito com barra final e por symlink: mesma mascara
out="$(sonda_em "$SOCK3" PATH="$TMP/pathbin/:$PATH")" || fail "PATH com barra: sessao falhou: $out"
grep -q BLOQUEADO <<< "$out" || fail "socket em diretorio do PATH com barra final alcancavel: $out"
ln -s "$TMP/pathbin" "$TMP/pathlink"
out="$(sonda_em "$TMP/pathlink/daemon.sock" PATH="$TMP/pathlink:$PATH")" || fail "PATH por symlink: sessao falhou: $out"
grep -q BLOQUEADO <<< "$out" || fail "socket em diretorio do PATH por symlink alcancavel: $out"
# 6d. o worktree (aqui sob /tmp) volta ao sandbox por bind: o socket nele nao
SOCK4="$REPO/daemon.sock"
daemon "$SOCK4"; SRV4=$!
for _ in $(seq 50); do [ -S "$SOCK4" ] && break; sleep 0.1; done
[ "$(python3 -c "$sonda" "$SOCK4")" = PONG ] || fail 'controle: socket no worktree nao respondeu no host'
for SONDA_MODO in impl verify; do
  out="$(sonda_em "$SOCK4")" || fail "worktree $SONDA_MODO: sessao falhou: $out"
  grep -q BLOQUEADO <<< "$out" || fail "socket no worktree sob /tmp alcancavel em $SONDA_MODO: $out"
done
SONDA_MODO=impl
# 6f. daemon em outro network namespace: fora de /proc/net/unix, mas conecta
# pelo caminho. So a variavel que aponta para ele (DOCKER_HOST) o revela.
SOCK5="$VARDIR/netns.sock"
bwrap --die-with-parent --unshare-net --ro-bind / / --dev /dev --proc /proc --bind "$VARDIR" "$VARDIR" \
  python3 -c 'import socket, sys
s = socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.listen(8)
while True:
    c, _ = s.accept(); c.sendall(b"PONG"); c.close()' "$SOCK5" &
SRV5=$!
for _ in $(seq 50); do [ -S "$SOCK5" ] && break; sleep 0.1; done
[ "$(python3 -c "$sonda" "$SOCK5")" = PONG ] || fail 'controle: socket de outro netns nao respondeu no host'
! grep -qF "$SOCK5" /proc/net/unix || fail 'controle: socket de outro netns listado em /proc/net/unix (o caso nao prova nada)'
out="$(sonda_em "$SOCK5" DOCKER_HOST="unix://$SOCK5")" || fail "netns: sessao falhou: $out"
grep -q BLOQUEADO <<< "$out" || fail "socket de outro netns apontado por DOCKER_HOST alcancavel: $out"
printf 'ok: runtime por symlink e sockets fora dos diretorios de runtime ficam mascarados\n'

# 6e. opcao do bwrap sem regra de visibilidade: recusa (fail-closed)
if out="$(bash -c 'source "$1/lib/isolate.sh"; ISOLATE_ARGS=(--ro-bind / / --opcao-nova x); _isolate_mask_socket_files "$HOME"' _ "$ROOT" 2>&1)"; then
  fail "opcao desconhecida do bwrap aceita pela mascara de sockets"
fi
grep -q 'sem regra de mascara' <<< "$out" || fail "recusa sem a causa: $out"

# 6h. variaveis com varios enderecos: o socket de outro netns aparece so pela
# variavel, em qualquer forma (unix:/c, segundo endereco do D-Bus, path= no
# meio dos pares, escape %xx do D-Bus para ',')
for forma in "unix:$SOCK5" "unix:abstract=x;unix:path=$SOCK5" "tcp:host=h,port=1;unix:guid=1,path=$SOCK5,x=y"; do
  out="$(sonda_em "$SOCK5" MEU_ENDERECO="$forma")" || fail "endereco '$forma': sessao falhou: $out"
  grep -q BLOQUEADO <<< "$out" || fail "socket de outro netns alcancavel pela variavel '$forma': $out"
done
mkdir -p "$VARDIR/a,b"
SOCK7="$VARDIR/a,b/netns.sock"
bwrap --die-with-parent --unshare-net --ro-bind / / --dev /dev --proc /proc --bind "$VARDIR" "$VARDIR" \
  python3 -c 'import socket, sys
s = socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.listen(8)
while True:
    c, _ = s.accept(); c.sendall(b"PONG"); c.close()' "$SOCK7" &
SRV7=$!
for _ in $(seq 50); do [ -S "$SOCK7" ] && break; sleep 0.1; done
[ "$(python3 -c "$sonda" "$SOCK7")" = PONG ] || fail 'controle: socket de outro netns (com virgula) nao respondeu no host'
out="$(sonda_em "$SOCK7" DBUS_SESSION_BUS_ADDRESS="unix:path=${SOCK7//,/%2c},guid=1")" || fail "escape: sessao falhou: $out"
grep -q BLOQUEADO <<< "$out" || fail "socket apontado com escape %2c do D-Bus alcancavel: $out"
out="$(MEU_ENDERECO="unix:abstract=x;unix:path=$SOCK5" bash -c '
  source "$1/lib/isolate.sh"; isolate_args impl "$2" || exit 9
  bwrap "${ISOLATE_ARGS[@]}" sh -c "printf \"[%s]\" \"\${MEU_ENDERECO-}\""' _ "$ROOT" "$REPO" 2>&1)" || fail "unset: sessao falhou: $out"
[ "$out" = "[]" ] || fail "variavel com o socket no segundo endereco chegou a sessao: $out"
printf 'ok: variaveis com varios enderecos, pares e escapes revelam o socket\n'

# 6i. o mesmo socket por outro caminho (bind mount do host): o alias tambem
# vira /dev/null. Primeiro o calculo dos aliases sobre um mountinfo
# sintetico: montagem mais longa que contem o caminho (tmpfs proprio, outro
# dispositivo que o da raiz), alias na raiz e escape octal (\040).
printf '%s\n' \
  '1 0 8:1 / / rw - ext4 /dev/sda rw' \
  '2 1 0:50 / /var/tmp/x/fs rw - tmpfs tmpfs rw' \
  '3 1 0:50 /alvo /var/tmp/x/alias rw - tmpfs tmpfs rw' \
  '4 1 8:1 /srv/a /mnt/b rw - ext4 /dev/sda rw' \
  '5 1 8:1 /esp\040aco /mnt/e rw - ext4 /dev/sda rw' > "$TMP/mountinfo"
out="$(bash -c 'source "$1/lib/isolate.sh"; _isolate_mount_aliases "$2" /var/tmp/x/fs/alvo/d.sock /srv/a/s.sock "/esp aco/z.sock"' _ "$ROOT" "$TMP/mountinfo" | sort)"
esperado="$(printf '%s\n' /mnt/b/s.sock /mnt/e/z.sock /var/tmp/x/alias/d.sock)"
[ "$out" = "$esperado" ] || fail "aliases calculados errado pelo mountinfo: $out"
if bash -c 'source "$1/lib/isolate.sh"; _isolate_mount_aliases /nao/existe /a' _ "$ROOT" >/dev/null 2>&1; then
  fail "mountinfo ilegivel aceito no calculo dos aliases"
fi
# De ponta a ponta: um bwrap externo faz as vezes do host; o socket mora num
# tmpfs proprio e o alias e um bind de um subdiretorio dele. Exige bwrap
# aninhado, que o runner do CI nao permite: sem ele, so este trecho e pulado.
if bwrap --die-with-parent --dev-bind / / bwrap --die-with-parent --dev-bind / / true 2>/dev/null; then
  FSDIR="$VARDIR/fs"
  mkdir -p "$FSDIR" "$VARDIR/alias"
  # (duas camadas: a origem de um --bind e lida na visao de quem chama o bwrap)
  out="$(bwrap --die-with-parent --dev-bind / / --tmpfs "$FSDIR" --dir "$FSDIR/alvo" \
      bwrap --die-with-parent --dev-bind / / --bind "$FSDIR/alvo" "$VARDIR/alias" bash -c '
    python3 -c "import socket, sys
s = socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.listen(8)
while True:
    c, _ = s.accept(); c.sendall(b\"PONG\"); c.close()" "$4" &
    srv=$!; trap "kill $srv 2>/dev/null || true" EXIT
    for _ in $(seq 50); do [ -S "$4" ] && break; sleep 0.1; done
    [ "$(python3 -c "$3" "$5")" = PONG ] || { echo "CONTROLE: alias nao responde"; exit 0; }
    source "$1/lib/isolate.sh"; isolate_args impl "$2" || exit 9
    bwrap "${ISOLATE_ARGS[@]}" python3 -c "$3" "$5"
    bwrap "${ISOLATE_ARGS[@]}" python3 -c "$3" "$4"
  ' _ "$ROOT" "$REPO" "$sonda" "$FSDIR/alvo/daemon.sock" "$VARDIR/alias/daemon.sock" 2>&1)" || fail "alias: sessao falhou: $out"
  ! grep -q CONTROLE <<< "$out" || fail "alias: $out"
  [ "$(grep -c BLOQUEADO <<< "$out")" -eq 2 ] || fail "socket alcancavel pelo alias de bind mount (ou pelo caminho original): $out"
  printf 'ok: socket visto por outro caminho (bind mount) tambem fica mascarado\n'
else
  printf 'aviso: bwrap aninhado indisponivel; alias de ponta a ponta nao exercitado (calculo coberto pelo mountinfo sintetico)\n'
fi

# 6j. socket com mais de um nome (hard link): os outros nomes so seriam
# achados varrendo o disco, entao recusa
SOCK8="$VARDIR/hl-alvo.sock"
daemon "$SOCK8"; SRV8=$!
for _ in $(seq 50); do [ -S "$SOCK8" ] && break; sleep 0.1; done
[ -S "$SOCK8" ] || fail 'socket do hard link nao subiu'
ln "$SOCK8" "$VARDIR/hardlink.sock"
# sob pipefail, como no loop.sh
if out="$(bash -o pipefail -c 'source "$1/lib/isolate.sh"; isolate_args impl "$2"' _ "$ROOT" "$REPO" 2>&1)"; then
  fail "socket com hard link aceito"
fi
grep -q 'mais de um nome' <<< "$out" || fail "recusa do hard link sem a causa: $out"
# um caminho que sumiu no meio da lista nao esconde o achado (pipefail)
c="$(bash -o pipefail -c 'source "$1/lib/isolate.sh"; _isolate_hardlinked /nao/existe "$2"' _ "$ROOT" "$VARDIR/hardlink.sock")"
[ "$c" = "$VARDIR/hardlink.sock" ] || fail "hard link escondido por caminho sumido na lista: '$c'"
rm -f "$VARDIR/hardlink.sock"
printf 'ok: socket do host com hard link recusa o isolamento\n'

# 7. diretorio de runtime que nao pode ser mascarado (a propria $HOME): recusa
if out="$(XDG_RUNTIME_DIR="$HOME" bash -c 'source "$1/lib/isolate.sh"; isolate_args impl "$2"' _ "$ROOT" "$REPO" 2>&1)"; then
  fail "XDG_RUNTIME_DIR=\$HOME aceito sem mascara"
fi
grep -q 'nao pode ser mascarado' <<< "$out" || fail "recusa sem a causa: $out"
printf 'ok: diretorio de runtime que nao pode ser mascarado recusa o isolamento\n'

# 8. socket escutando com caminho relativo: /proc/net/unix nao diz onde ele
# esta, entao nao ha como mascara-lo. Recusa (fail-closed).
mkdir -p "$VARDIR/rel"
(cd "$VARDIR/rel" && exec python3 -c 'import socket
s = socket.socket(socket.AF_UNIX); s.bind("relativo.sock"); s.listen(8)
while True:
    c, _ = s.accept(); c.close()') &
SRV6=$!
for _ in $(seq 50); do [ -S "$VARDIR/rel/relativo.sock" ] && break; sleep 0.1; done
grep -q ' relativo.sock$' /proc/net/unix || fail 'controle: socket relativo nao aparece em /proc/net/unix'
if out="$(bash -c 'source "$1/lib/isolate.sh"; isolate_args impl "$2"' _ "$ROOT" "$REPO" 2>&1)"; then
  fail "socket relativo escutando aceito sem mascara"
fi
grep -q 'caminho relativo' <<< "$out" || fail "recusa sem a causa: $out"
kill "$SRV6"
printf 'ok: socket relativo escutando no host recusa o isolamento\n'

# 9. HOME canonica = /: a excecao da $HOME cobriria todos os sockets. Recusa.
if out="$(HOME=/ bash -c 'source "$1/lib/isolate.sh"; isolate_args impl "$2"' _ "$ROOT" "$REPO" 2>&1)"; then
  fail "HOME=/ aceito (a mascara de sockets nao cobriria nada)"
fi
grep -q 'HOME e /' <<< "$out" || fail "recusa sem a causa: $out"
trap - EXIT
cleanup
printf 'ok: HOME igual a / recusa o isolamento\n'
