#!/usr/bin/env bash
# Isolamento em maquina com outros programas em uso: centenas de sockets deles nao
# atrasam a montagem do sandbox, cada um que a sessao veria continua mascarado, e
# o que o dono apaga no meio do run nao derruba o run.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=/dev/null
source "$ROOT/lib/isolate.sh"
require_isolation
command -v python3 >/dev/null || fail 'python3 ausente (necessario para criar os sockets de teste)'

TMP="$(mktemp -d)"
# fora da $HOME e do /tmp: nenhuma mascara de pasta cobre
VARDIR="$(mktemp -d /var/tmp/loop-enginner-sock-test.XXXXXX)"
SRV=""
cleanup() {
  [ -z "$SRV" ] || { kill "$SRV" 2>/dev/null || true; wait "$SRV" 2>/dev/null || true; }
  rm -rf "$TMP" "$VARDIR"
}
trap cleanup EXIT

mkdir -p "$TMP/repo/.loop-enginner" "$VARDIR/outros" "$VARDIR/montado"
git -C "$TMP/repo" init -q
python3 - "$VARDIR" <<'PY' &
import os, socket, sys, time
d = sys.argv[1]; abertos = []
for nome in ["outros/s%03d" % i for i in range(300)] + ["outros/montado", "montado/com espaco"]:
    s = socket.socket(socket.AF_UNIX); s.bind(os.path.join(d, nome)); s.listen(1); abertos.append(s)
open(os.path.join(d, "pronto"), "w").close()
time.sleep(600)
PY
SRV=$!
for _ in $(seq 100); do [ -e "$VARDIR/pronto" ] && break; sleep 0.1; done
[ -e "$VARDIR/pronto" ] || fail 'os sockets de teste nao subiram'

# conta as comparacoes de caminho: tempo varia com a carga da maquina, isto nao
eval "original$(declare -f _isolate_covers | sed '1s/^_isolate_covers//')"
_isolate_covers() { comparacoes=$((comparacoes + 1)); original "$@"; }

# so os do caminho dado: o host pode espelhar a pasta em outro (ex.: WSLg)
mascarados() {
  local i
  for ((i = 0; i + 2 < ${#ISOLATE_ARGS[@]}; i++)); do
    [ "${ISOLATE_ARGS[i]} ${ISOLATE_ARGS[i+1]}" = '--ro-bind /dev/null' ] && printf '%s\n' "${ISOLATE_ARGS[i+2]}"
  done | while IFS= read -r i; do [[ "$i" != "$1"/* ]] || printf '%s\n' "$i"; done | LC_ALL=C sort
}

# A lista de sockets do host varia; a conta usa so os da pasta de teste.
montagem=(--ro-bind / / --tmpfs /tmp --ro-bind "$VARDIR/montado" "$VARDIR/copia")
comparacoes=0
ISOLATE_ARGS=("${montagem[@]}")
_isolate_mask_socket_files || fail 'a mascara de sockets recusou a montagem'
com_todos=$comparacoes

{ printf '%s\n' "$VARDIR"/outros/*; printf '%s\n' "$VARDIR/montado/com espaco" "$VARDIR/copia/com espaco"; } |
  LC_ALL=C sort > "$TMP/esperado"
mascarados "$VARDIR" > "$TMP/obtido"
diff -u "$TMP/esperado" "$TMP/obtido" || fail 'socket visivel na sessao ficou sem mascara (ou sobrou mascara)'
printf 'ok: %s sockets mascarados, inclusive o que tem nome de montagem e o que aparece em dois caminhos\n' "$(wc -l < "$TMP/esperado")"

kill "$SRV"; wait "$SRV" 2>/dev/null || true; SRV=""
rm -f "$VARDIR"/outros/*
comparacoes=0
ISOLATE_ARGS=("${montagem[@]}")
_isolate_mask_socket_files || fail 'a mascara de sockets recusou a montagem sem os sockets de teste'
# um a um, os 300 custariam mais de 1200 comparacoes
[ $((com_todos - comparacoes)) -lt 200 ] ||
  fail "a montagem compara caminhos para cada socket do host: $((com_todos - comparacoes)) comparacoes a mais com 300 sockets"
printf 'ok: 300 sockets de outros programas somam so %s comparacoes\n' "$((com_todos - comparacoes))"

# Um socket que some durante a sessao: antes, todo git do motor falhava e o run
# parava com o alerta de que os controles do git mudaram.
mkdir -p "$TMP/bin" "$TMP/h/.codex"
printf '{}\n' > "$TMP/h/.codex/auth.json"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
case "$*" in *--version*) echo 'codex-cli 0.172.0'; exit 0 ;; esac
cat > /dev/null
: > sessao
for _ in $(seq 300); do [ -e apagado ] && break; sleep 0.1; done
echo ok > result.txt
echo 'TASK 1: DONE'
MOCK
chmod +x "$TMP/bin/codex"
git_init_repo "$TMP/repo"
printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$TMP/repo/PHASES.md"
printf 'sessao\napagado\n' > "$TMP/repo/.gitignore"
git -C "$TMP/repo" add PHASES.md .gitignore
git -C "$TMP/repo" commit -qm base
alheio="$VARDIR/outros/alheio.sock"
python3 -c 'import socket,sys,time; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.listen(1); time.sleep(600)' "$alheio" &
SRV=$!
for _ in $(seq 100); do [ -S "$alheio" ] && break; sleep 0.1; done
[ -S "$alheio" ] || fail 'o socket alheio nao subiu'
(
  for _ in $(seq 600); do [ -e "$TMP/repo/sessao" ] && break; sleep 0.1; done
  rm -f "$alheio"; : > "$TMP/repo/apagado"
) &
vigia=$!
rc=0
( cd "$TMP/repo" && HOME="$TMP/h" PATH="$TMP/bin:/usr/bin:/bin" bash "$ROOT/lib/loop.sh" --engine codex --isolate \
    --no-verify --max-cycles 1 --debug-rounds 0 --test-cmd 'test -s result.txt' PHASES.md ) > "$TMP/run.log" 2>&1 < /dev/null || rc=$?
wait "$vigia"
[ ! -e "$alheio" ] && [ -e "$TMP/repo/sessao" ] || { cat "$TMP/run.log"; fail 'controle: o socket nao sumiu durante a sessao'; }
[ "$rc" -eq 0 ] || { cat "$TMP/run.log"; fail "o run caiu porque outro programa apagou um socket dele (saida $rc)"; }
printf 'ok: socket de outro programa que some no meio do run nao derruba o run\n'

# Repete so o que nao comecou, e so quando a causa e um socket que sumiu.
_ISOLATE_SOCK=([/dentro/sumiu]="$TMP/sumiu" [/dentro/existe]="$TMP/repo")
conta() {
  printf x >> "$TMP/vezes"
  [ "$1" != comecou ] || printf x >&9
  echo "bwrap: Can't create file at /dentro/$1: Read-only file system" >&2
  [ "$(wc -c < "$TMP/vezes")" -ge "$2" ]
}
for caso in 'sumiu 3 0 3' 'comecou 3 1 1' 'existe 3 1 1' 'outro 3 1 1' 'sumiu 999 1 100'; do
  read -r modo ate saida vezes <<< "$caso"
  : > "$TMP/vezes"; rc=0
  isolate_retry conta "$modo" "$ate" 2> "$TMP/err" || rc=$?
  [ "$rc $(wc -c < "$TMP/vezes")" = "$saida $vezes" ] || fail "isolate_retry ($caso): saida $rc em $(wc -c < "$TMP/vezes") vezes"
done
grep -q "Can't create" "$TMP/err" || fail 'a montagem que nunca comecou nao disse por que'
: > "$TMP/vezes"
some_e_volta() { conta sumiu 2 && "${ISOLATE_START[@]}" sh -c 'echo saida; echo aviso >&2'; }
[ "$(isolate_retry some_e_volta 2>&1)" = $'saida\naviso' ] || fail 'a tentativa descartada deixou rastro na saida do comando'
printf 'ok: a montagem se repete so por socket que sumiu, sem rastro na saida do comando\n'

# A mascara so sai quando o socket sumiu do host, e volta se ele voltar.
_ISOLATE_SOCK=([/dentro/a]="$TMP/a" [/dentro/b]="$TMP/b")
: > "$TMP/a"
args=(--ro-bind / / --ro-bind /dev/null /dentro/a --ro-bind /dev/null /dentro/b --ro-bind /dev/null /outra)
isolate_live_args "${args[@]}"
[ "${ISOLATE_LIVE[*]}" = '--ro-bind / / --ro-bind /dev/null /dentro/a --ro-bind /dev/null /outra' ] || fail "mascaras vivas: ${ISOLATE_LIVE[*]}"
: > "$TMP/b"
isolate_live_args "${args[@]}"
[ "${ISOLATE_LIVE[*]}" = "${args[*]}" ] || fail 'a mascara nao voltou com o socket'
printf 'ok: so perde a mascara o socket que nao existe mais no host\n'

# O socket volta entre a conferencia e o comando: o comando nao comeca sem a mascara.
_ISOLATE_SOCK=(["$VARDIR/outros/volta"]="$VARDIR/outros/volta")
: > "$TMP/vezes"
volta() {
  printf x >> "$TMP/vezes"
  isolate_live_args --ro-bind / / --dev /dev --ro-bind /dev/null "$VARDIR/outros/volta"
  : > "$VARDIR/outros/volta"
  bwrap "${ISOLATE_LIVE[@]}" "${ISOLATE_START[@]}" sh -c '[ -c "$1" ] && echo mascarado || echo EXPOSTO' _ "$VARDIR/outros/volta"
}
out="$(isolate_retry volta 2>&1)" || fail "o comando nao rodou depois que o socket voltou: $out"
[ "$out $(wc -c < "$TMP/vezes")" = 'mascarado 2' ] || fail "socket que voltou: $out em $(wc -c < "$TMP/vezes") tentativas"
printf 'ok: socket que volta antes do comando comecar e mascarado de novo\n'
