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

# 5. a sessao nao planta codigo que o motor executa no host: hooks e config do
#    git ficam somente leitura (o index continua gravavel)
isolate_args impl "$REPO"
bwrap "${ISOLATE_ARGS[@]}" bash -c "
  touch '$REPO/.git/hooks/pre-commit' 2>/dev/null && echo HOOK-ESCRITO
  printf '[core]\\n\\thooksPath = /tmp\\n' >> '$REPO/.git/config' 2>/dev/null && echo CONFIG-ESCRITA
  git -C '$REPO' add dentro.txt && echo index-ok
" > "$TMP/git.out" 2>&1 || true
! grep -q HOOK-ESCRITO "$TMP/git.out" && [ ! -e "$REPO/.git/hooks/pre-commit" ] || fail 'sessao plantou hook do git'
! grep -q CONFIG-ESCRITA "$TMP/git.out" && ! grep -q hooksPath "$REPO/.git/config" || fail 'sessao alterou .git/config'
grep -q index-ok "$TMP/git.out" || { cat "$TMP/git.out"; fail 'sessao perdeu o git add'; }
printf 'ok: hooks e config do git somente leitura; index gravavel\n'

# 6. sem terminal de controle: a sessao vira lider de uma sessao nova (TIOCSTI)
isolate_args impl "$REPO"
# Com --unshare-pid, a sessao herdada do host aparece como sid 0; a criada por
# --new-session pertence ao namespace (sid != 0).
lider="$(bwrap "${ISOLATE_ARGS[@]}" bash -c 'read -r -a st < /proc/$$/stat; [ "${st[5]}" != 0 ] && echo lider || echo herdada')"
[ "$lider" = lider ] || fail "sessao isolada herdou a sessao do terminal ($lider)"
printf 'ok: sessao isolada sem terminal de controle (--new-session)\n'

# 7. worktree ligado: o arquivo .git nao pode ser reapontado, e um gitdir fora
#    do repositorio conhecido e recusado
git -C "$REPO" -c user.email=t@x.invalid -c user.name=t commit -q -m base
git -C "$REPO" worktree add -q "$TMP/wt" 2>/dev/null
isolate_args impl "$TMP/wt" || fail 'worktree ligado legitimo recusado'
bwrap "${ISOLATE_ARGS[@]}" bash -c "printf 'gitdir: $TMP/fora\\n' > '$TMP/wt/.git' 2>/dev/null && echo GITFILE-ESCRITO" > "$TMP/wt.out" 2>&1 || true
! grep -q GITFILE-ESCRITO "$TMP/wt.out" && grep -q "gitdir: $REPO/.git/worktrees" "$TMP/wt/.git" || fail 'sessao reapontou o .git do worktree'
mkdir -p "$TMP/falso/worktrees/x" "$TMP/wt2"
printf 'ref: refs/heads/main\n' > "$TMP/falso/worktrees/x/HEAD"
printf '%s\n' "$HOME" > "$TMP/falso/worktrees/x/commondir"
printf 'gitdir: %s\n' "$TMP/falso/worktrees/x" > "$TMP/wt2/.git"
if isolate_args impl "$TMP/wt2" 2>"$TMP/falso.err"; then
  fail "gitdir forjado aceito (montaria: ${ISOLATE_ARGS[*]})"
fi
printf 'ok: .git do worktree somente leitura e gitdir forjado recusado\n'

# 8. hooks versionados no worktree (core.hooksPath relativo, ex.: husky) tambem
#    ficam somente leitura: o motor os rodaria no host no commit da fase
git -C "$REPO" config core.hooksPath .githooks
mkdir -p "$REPO/.githooks"
isolate_args impl "$REPO"
bwrap "${ISOLATE_ARGS[@]}" bash -c "touch '$REPO/.githooks/pre-commit' 2>/dev/null && echo HOOK-ESCRITO; touch '$REPO/outro.txt' && echo worktree-ok" > "$TMP/hp.out" 2>&1 || true
! grep -q HOOK-ESCRITO "$TMP/hp.out" && [ ! -e "$REPO/.githooks/pre-commit" ] || fail 'sessao escreveu no core.hooksPath do worktree'
grep -q worktree-ok "$TMP/hp.out" || fail 'worktree deixou de ser gravavel'
printf 'ok: core.hooksPath dentro do worktree tambem somente leitura\n'

# 9. gitdir forjado que aponta para um repositorio real (com HEAD), mas fora
#    de <common-dir>/worktrees/, tambem e recusado
mkdir -p "$TMP/falso2/x" "$TMP/wt3"
printf 'ref: refs/heads/main\n' > "$TMP/falso2/x/HEAD"
printf '%s\n' "$REPO/.git" > "$TMP/falso2/x/commondir"
printf 'gitdir: %s\n' "$TMP/falso2/x" > "$TMP/wt3/.git"
if isolate_args impl "$TMP/wt3" 2>/dev/null; then fail 'gitdir fora de worktrees/ aceito'; fi
printf 'ok: gitdir fora de <common-dir>/worktrees/ recusado\n'

# 10. repositorio sem diretorio de hooks: a sessao nao consegue cria-lo
R2="$TMP/sem-hooks"
mkdir -p "$R2"
git -C "$R2" init -q
rm -rf "$R2/.git/hooks"
isolate_args impl "$R2"
bwrap "${ISOLATE_ARGS[@]}" bash -c "mkdir -p '$R2/.git/hooks' 2>/dev/null; touch '$R2/.git/hooks/pre-commit' 2>/dev/null && echo HOOK-ESCRITO" > "$TMP/sh.out" 2>&1 || true
! grep -q HOOK-ESCRITO "$TMP/sh.out" && [ ! -e "$R2/.git/hooks/pre-commit" ] || fail 'sessao criou hook num repo sem diretorio de hooks'
printf 'ok: repositorio sem hooks nao ganha hook criado pela sessao\n'
