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
