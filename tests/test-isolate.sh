#!/usr/bin/env bash
# lib/isolate.sh: sessao isolada com bwrap escreve so no worktree (impl) e nunca
# na $HOME, fora do worktree ou em .loop-enginner/. Sem suporte a user
# namespace o teste se declara PULADO (nunca verde em silencio).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# shellcheck source=/dev/null
source "$ROOT/lib/isolate.sh"

# 1. fail-closed: sem bwrap no PATH o check falha explicando
mkdir -p "$TMP/vazio"
if out="$(PATH="$TMP/vazio" isolate_check 2>&1)"; then fail 'isolate_check passou sem bwrap'; fi
grep -q 'bwrap' <<< "$out" || fail "mensagem sem citar bwrap: $out"
mkdir -p "$TMP/bwrap-quebrado"
printf '#!/bin/sh\necho "bwrap: setting up uid map: Permission denied" >&2\nexit 1\n' > "$TMP/bwrap-quebrado/bwrap"
chmod +x "$TMP/bwrap-quebrado/bwrap"
if out="$(PATH="$TMP/bwrap-quebrado:/usr/bin:/bin" isolate_check 2>&1)"; then fail 'isolate_check passou com bwrap que nao cria sandbox'; fi
grep -q 'uid map' <<< "$out" || fail "mensagem sem a causa do bwrap: $out"
printf 'ok: isolate_check e fail-closed sem bwrap e com sandbox bloqueado\n'

if ! isolate_check >/dev/null 2>&1; then
  printf 'PULADO: bwrap indisponivel ou user namespace bloqueado (%s)\n' "$(isolate_check 2>&1 | head -1)"
  exit 0
fi

REPO="$TMP/repo"
mkdir -p "$REPO/.loop-enginner" "$TMP/fora"
git -C "$REPO" init -q
H="$HOME/.loop-enginner-isolate-test-$$"
rm -f "$H"

# run_isolated MODO SCRIPT: roda bash -c SCRIPT dentro do isolamento
run_isolated() {
  isolate_args "$1" "$REPO"
  bwrap "${ISOLATE_ARGS[@]}" bash -c "$2"
}

# 2. impl: escreve no worktree e no git-dir; nada na $HOME, em .loop-enginner/ ou fora
run_isolated impl "
  touch '$REPO/dentro.txt' && echo dentro-ok
  touch '$REPO/.git/marca' && echo git-ok
  touch '$REPO/.loop-enginner/x' 2>/dev/null && echo estado-ESCRITO
  touch '$H' 2>/dev/null && echo home-ESCRITA
  touch '$TMP/fora/x' 2>/dev/null; true
  touch /tmp/privado && echo tmp-ok
" > "$TMP/impl.out" 2>&1 || true
grep -q dentro-ok "$TMP/impl.out" && [ -f "$REPO/dentro.txt" ] || { cat "$TMP/impl.out"; fail 'impl nao escreveu no worktree'; }
grep -q git-ok "$TMP/impl.out" && [ -f "$REPO/.git/marca" ] || fail 'impl nao escreveu no git-dir'
grep -q tmp-ok "$TMP/impl.out" || fail 'impl sem /tmp gravavel'
! grep -q estado-ESCRITO "$TMP/impl.out" && [ ! -e "$REPO/.loop-enginner/x" ] || fail 'impl escreveu em .loop-enginner/'
! grep -q home-ESCRITA "$TMP/impl.out" && [ ! -e "$H" ] || { rm -f "$H"; fail 'impl escreveu na $HOME'; }
[ ! -e "$TMP/fora/x" ] || fail 'impl escreveu fora do worktree'
[ ! -e /tmp/privado ] || { rm -f /tmp/privado; fail '/tmp da sessao nao e privado'; }
printf 'ok: impl escreve so no worktree e no git-dir (nao na $HOME, em .loop-enginner/ ou fora)\n'

# 3. verify: o worktree e somente leitura
run_isolated verify "touch '$REPO/verify.txt' 2>/dev/null && echo ESCRITO; cat '$REPO/dentro.txt' >/dev/null && echo leitura-ok" > "$TMP/verify.out" 2>&1 || true
grep -q leitura-ok "$TMP/verify.out" || { cat "$TMP/verify.out"; fail 'verify nao le o worktree'; }
! grep -q ESCRITO "$TMP/verify.out" && [ ! -e "$REPO/verify.txt" ] || fail 'verify escreveu no worktree'
printf 'ok: verify le o worktree sem poder escrever\n'

# 4. diretorio extra (estado do provider) fica gravavel; ausente e ignorado
mkdir -p "$TMP/estado"
isolate_args impl "$REPO" "$TMP/estado" "$TMP/nao-existe"
bwrap "${ISOLATE_ARGS[@]}" bash -c "touch '$TMP/estado/sessao'" || fail 'diretorio de estado nao gravavel'
[ -f "$TMP/estado/sessao" ] || fail 'escrita no diretorio de estado nao chegou ao host'
printf 'ok: diretorios de estado do provider ficam gravaveis\n'
