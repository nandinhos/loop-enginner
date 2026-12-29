#!/usr/bin/env bash
# Duas suítes com diretórios temporários distintos disputam a mesma trava.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=lib/isolate.sh
source "$ROOT/lib/isolate.sh"
isolate_check >/dev/null 2>&1 || require_isolation

TMP="$(mktemp -d)"
primeiro=""
segundo=""
cleanup() {
  local pid
  for pid in "$primeiro" "$segundo"; do
    [ -n "$pid" ] || continue
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  done
  rm -rf "$TMP"
}
trap cleanup EXIT
mkdir "$TMP/outro-tmp"
eventos="$TMP/eventos"

espera_marca() {
  local marca="$1" limite=$((SECONDS + $2)) pid="${3:-}"
  while [ ! -e "$marca" ]; do
    (( SECONDS < limite )) || fail "marca não apareceu: ${marca##*/}"
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
      [ -e "$marca" ] || fail "processo terminou sem criar a marca: ${marca##*/}"
      return 0
    fi
    sleep 0.1
  done
}

(
  require_isolation
  printf 'primeiro início\n' >> "$eventos"
  : > "$TMP/primeiro-iniciou"
  espera_marca "$TMP/segundo-tentou" 120
  printf 'primeiro fim\n' >> "$eventos"
) &
primeiro=$!
espera_marca "$TMP/primeiro-iniciou" 900 "$primeiro"

(
  export TMPDIR="$TMP/outro-tmp"
  # Sinaliza a tentativa e deixa a aquisição a cargo do flock real.
  flock() {
    : > "$TMP/segundo-tentou"
    command flock "$@"
  }
  require_isolation
  printf 'segundo início\n' >> "$eventos"
  # No código base, a tentativa só é observável depois do início.
  : > "$TMP/segundo-tentou"
  printf 'segundo fim\n' >> "$eventos"
) &
segundo=$!

wait "$primeiro"
primeiro=""
wait "$segundo"
segundo=""
ordem="$(cat "$eventos")"
if [ "$ordem" != $'primeiro início\nprimeiro fim\nsegundo início\nsegundo fim' ]; then
  printf '%s\n' "$ordem" >&2
  fail 'as suítes de isolamento se sobrepuseram'
fi
printf 'ok: as suítes de isolamento executam uma por vez\n'

# 2. Uma suíte que termina deixando um processo vivo (como um daemon de
#    teste que sobrevive à limpeza) não segura a trava: no CI da v0.10.5,
#    um órfão herdou o descritor e cada suíte seguinte esperou 900 s.
orfao_pid_file="$TMP/orfao.pid"
(
  require_isolation
  sleep 600 &
  printf '%s\n' "$!" > "$orfao_pid_file"
)
orfao="$(cat "$orfao_pid_file")"
kill -0 "$orfao" 2>/dev/null || fail 'controle: o processo órfão não ficou vivo'
rc=0
# em outro processo e com limite: no defeito, a espera nunca termina sozinha
timeout 30 env ISOLATION_LOCK_WAIT=10 bash -c '. "$1/tests/lib.sh"; source "$1/lib/isolate.sh"; require_isolation' _ "$ROOT" || rc=$?
kill "$orfao" 2>/dev/null || true
[ "$rc" -eq 0 ] || fail 'a trava ficou presa com um processo deixado pela suíte anterior'
printf 'ok: processo deixado por uma suíte não segura a trava\n'

# 3. Compartilhadas entram juntas; a exclusiva espera a compartilhada e vice-versa.
tenta() { timeout 30 env ISOLATION_LOCK_WAIT=1 bash -c '. "$1/tests/lib.sh"; source "$1/lib/isolate.sh"; require_isolation $2' _ "$ROOT" "$1" >/dev/null 2>&1; }
for modo in compartilhada ''; do
  rm -f "$TMP/dentro" "$TMP/sai"
  (
    require_isolation $modo
    : > "$TMP/dentro"
    espera_marca "$TMP/sai" 120
  ) &
  primeiro=$!
  espera_marca "$TMP/dentro" 900 "$primeiro"
  ! tenta '' || fail "exclusiva entrou com uma ${modo:-exclusiva} dentro"
  if [ -n "$modo" ]; then
    tenta compartilhada || fail 'compartilhada nao entrou com outra compartilhada'
  else
    ! tenta compartilhada || fail 'compartilhada entrou com uma exclusiva dentro'
  fi
  : > "$TMP/sai"
  wait "$primeiro"
  primeiro=""
done
printf 'ok: compartilhadas rodam juntas e nunca com uma exclusiva\n'
